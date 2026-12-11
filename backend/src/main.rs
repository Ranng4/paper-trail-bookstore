mod auth;
mod catalog;
mod gateway;
mod orders;
mod staff;

use axum::{
    http::StatusCode,
    response::{IntoResponse, Response},
    Json, Router,
};
use sea_orm::{
    ConnectOptions, ConnectionTrait, Database, DatabaseConnection, DbBackend, DbErr,
    FromQueryResult, Statement, Value,
};
use serde::Serialize;
use std::{net::SocketAddr, path::PathBuf, time::Duration};

#[derive(Clone)]
pub struct App {
    db: DatabaseConnection,
    secure_cookie: bool,
}

pub struct ApiError(StatusCode, &'static str);
type Api<T> = Result<Json<T>, ApiError>;

impl ApiError {
    fn invalid(message: &'static str) -> Self {
        Self(StatusCode::BAD_REQUEST, message)
    }
    fn missing(message: &'static str) -> Self {
        Self(StatusCode::NOT_FOUND, message)
    }
    fn conflict(message: &'static str) -> Self {
        Self(StatusCode::CONFLICT, message)
    }
    fn internal() -> Self {
        Self(
            StatusCode::INTERNAL_SERVER_ERROR,
            "暂时无法完成操作，请重试。",
        )
    }
    fn unavailable() -> Self {
        Self(
            StatusCode::SERVICE_UNAVAILABLE,
            "书店暂时繁忙，请稍后重试。",
        )
    }
}

#[derive(Serialize)]
struct Message {
    message: &'static str,
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let mut response = (self.0, Json(Message { message: self.1 })).into_response();
        if self.0 == StatusCode::SERVICE_UNAVAILABLE {
            response
                .headers_mut()
                .insert(axum::http::header::RETRY_AFTER, "1".parse().unwrap());
            response.headers_mut().insert(
                axum::http::header::CACHE_CONTROL,
                "no-store".parse().unwrap(),
            );
        }
        response
    }
}

impl From<DbErr> for ApiError {
    fn from(error: DbErr) -> Self {
        use sea_orm::{sqlx::Error as SqlxError, RuntimeErr};
        if matches!(
            &error,
            DbErr::ConnectionAcquire(_)
                | DbErr::Conn(_)
                | DbErr::Exec(RuntimeErr::SqlxError(
                    SqlxError::PoolClosed | SqlxError::PoolTimedOut | SqlxError::Io(_)
                ))
                | DbErr::Query(RuntimeErr::SqlxError(
                    SqlxError::PoolClosed | SqlxError::PoolTimedOut | SqlxError::Io(_)
                ))
        ) {
            return Self::unavailable();
        }
        let detail = error.to_string();
        for (code, message) in [
            (
                "INSUFFICIENT_BALANCE",
                "余额或可用透支额度不足，请先为客户入账。",
            ),
            ("INSUFFICIENT_STOCK", "库存不足，请先完成采购入库。"),
            ("ALREADY_SHIPPED", "该订单已发货，请刷新列表。"),
            ("ALREADY_RECEIVED", "该采购单已入库，请刷新列表。"),
            ("EMPTY_ORDER", "订单缺少有效明细，无法发货。"),
            ("INVALID_SHIPMENT", "请填写承运商及运单号。"),
            ("INVALID_AMOUNT", "入账金额须大于零。"),
            ("Duplicate entry", "记录已存在，请检查编号、账号或运单号。"),
            ("1213", "记录正在被其他操作更新，请重试。"),
            ("1205", "记录正在被其他操作更新，请重试。"),
        ] {
            if detail.contains(code) {
                return Self::conflict(message);
            }
        }
        for (code, message) in [
            ("ORDER_NOT_FOUND", "找不到该订单。"),
            ("PURCHASE_NOT_FOUND", "找不到该采购单。"),
            ("CUSTOMER_NOT_FOUND", "找不到该客户。"),
        ] {
            if detail.contains(code) {
                return Self::missing(message);
            }
        }
        eprintln!("数据库操作失败：{error}");
        Self::internal()
    }
}

#[derive(Serialize)]
struct Saved {
    id: i64,
}

fn stmt(sql: impl Into<String>, values: Vec<Value>) -> Statement {
    Statement::from_sql_and_values(DbBackend::MySql, sql, values)
}

async fn rows<T: FromQueryResult, C: ConnectionTrait>(
    db: &C,
    sql: impl Into<String>,
    values: Vec<Value>,
) -> Result<Vec<T>, ApiError> {
    Ok(T::find_by_statement(stmt(sql, values)).all(db).await?)
}

async fn row<T: FromQueryResult, C: ConnectionTrait>(
    db: &C,
    sql: impl Into<String>,
    values: Vec<Value>,
) -> Result<Option<T>, ApiError> {
    Ok(T::find_by_statement(stmt(sql, values)).one(db).await?)
}

fn field(value: &str, max: usize, required: bool) -> Result<String, ApiError> {
    let value = value.trim();
    if (required && value.is_empty()) || value.chars().count() > max {
        return Err(ApiError::invalid("请检查必填项和字段长度。"));
    }
    Ok(value.to_owned())
}

fn discount(level: u8) -> u8 {
    match level {
        1 => 10,
        4 => 20,
        5 => 25,
        _ => 15,
    }
}

async fn apply_schema(db: &DatabaseConnection) -> Result<(), DbErr> {
    let mut delimiter = ";";
    let mut statement = String::new();
    for line in include_str!("../../database/schema.sql").lines() {
        let line = line.trim_end();
        if let Some(value) = line.strip_prefix("DELIMITER ") {
            delimiter = value;
        } else if let Some(last) = line.strip_suffix(delimiter) {
            statement.push_str(last);
            db.execute_unprepared(&statement).await?;
            statement.clear();
        } else {
            statement.push_str(line);
            statement.push('\n');
        }
    }
    Ok(())
}

#[tokio::main(worker_threads = 4)]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let project = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("..");
    let _ = dotenvy::from_path(project.join(".env"));
    let db_url = std::env::var("BOOKSTORE_DB")
        .unwrap_or_else(|_| configuration_error("请在 lab6/.env 设置 BOOKSTORE_DB。"));
    if cfg!(windows) {
        let database = db_url
            .parse::<sea_orm::sqlx::mysql::MySqlConnectOptions>()
            .unwrap_or_else(|_| configuration_error("BOOKSTORE_DB 格式无效，请检查 .env。"));
        if database.get_port() != 3306
            || !matches!(
                database.get_host(),
                "127.0.0.1" | "localhost" | "::1" | "[::1]"
            )
        {
            configuration_error(
                "Windows 书店需连接本机 MySQL80（端口 3306），请检查 BOOKSTORE_DB。",
            );
        }
    }
    let args: Vec<String> = std::env::args().skip(1).collect();
    let initializing = args.iter().any(|arg| arg == "--init");
    let worker = args
        .first()
        .filter(|arg| arg.as_str() == "--worker")
        .map(|_| {
            args.get(1)
                .and_then(|number| number.parse::<usize>().ok())
                .ok_or("工作进程编号无效。")
        })
        .transpose()?;
    if !initializing && worker.is_none() {
        let bind: SocketAddr = std::env::var("BOOKSTORE_BIND")
            .unwrap_or_else(|_| "127.0.0.1:8420".into())
            .parse()
            .unwrap_or_else(|_| configuration_error("BOOKSTORE_BIND 需为有效的监听地址。"));
        return gateway::serve(bind, project.join("frontend/dist")).await;
    }
    let mut options = ConnectOptions::new(db_url);
    options
        .connect_lazy(!initializing)
        .max_connections(8)
        .acquire_timeout(Duration::from_secs(3))
        .connect_timeout(Duration::from_secs(5))
        .idle_timeout(Duration::from_secs(90))
        .sqlx_logging(false)
        .map_sqlx_mysql_opts(|options| options.timezone(Some("+00:00".to_owned())));
    let db = Database::connect(options)
        .await
        .map_err(|_| "无法连接 MySQL，请检查服务、数据库名称及账号权限。")?;
    if initializing {
        apply_schema(&db).await?;
        if args.iter().any(|arg| arg == "--demo") {
            catalog::seed(&db).await?;
        }
        if let Ok(username) = std::env::var("BOOKSTORE_STAFF_USER") {
            let password = std::env::var("BOOKSTORE_STAFF_PASSWORD")?;
            auth::provision_staff(&db, &username, &password).await?;
        }
        println!("数据库初始化完成。");
        return Ok(());
    }
    let state = App {
        db,
        secure_cookie: std::env::var("BOOKSTORE_SECURE_COOKIE").as_deref() == Ok("1"),
    };
    let router = Router::new()
        .route("/internal/ready", axum::routing::get(worker_ready))
        .nest(
            "/api",
            auth::routes()
                .merge(catalog::routes())
                .merge(orders::routes())
                .merge(staff::routes()),
        )
        .with_state(state.clone());
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await?;
    println!("{}", listener.local_addr()?.port());
    if worker == Some(0) {
        tokio::spawn(clean_sessions(state.db));
    }
    axum::serve(listener, router)
        .with_graceful_shutdown(async {
            use tokio::io::AsyncReadExt;
            let _ = tokio::io::stdin().read(&mut [0_u8; 1]).await;
        })
        .await?;
    Ok(())
}

fn configuration_error(message: &str) -> ! {
    eprintln!("{message}");
    std::process::exit(2)
}

async fn worker_ready(axum::extract::State(state): axum::extract::State<App>) -> StatusCode {
    let query = state
        .db
        .query_one(stmt("SELECT 1 FROM books LIMIT 1", vec![]));
    if matches!(
        tokio::time::timeout(Duration::from_millis(850), query).await,
        Ok(Ok(_))
    ) {
        StatusCode::NO_CONTENT
    } else {
        StatusCode::SERVICE_UNAVAILABLE
    }
}

async fn clean_sessions(db: DatabaseConnection) {
    let mut ticker = tokio::time::interval(Duration::from_secs(30 * 60));
    ticker.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
    ticker.tick().await;
    loop {
        ticker.tick().await;
        let _ = db
            .execute_unprepared("DELETE FROM sessions WHERE expires_at <= CURRENT_TIMESTAMP")
            .await;
    }
}
