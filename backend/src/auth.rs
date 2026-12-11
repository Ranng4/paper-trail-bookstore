use crate::{discount, field, row, stmt, Api, ApiError, App, Message};
use argon2::{
    password_hash::{rand_core::OsRng, PasswordHash, SaltString},
    Argon2, PasswordHasher, PasswordVerifier,
};
use axum::{
    extract::State,
    http::{header, HeaderMap, HeaderValue, StatusCode},
    routing::{get, post},
    Json, Router,
};
use rust_decimal::Decimal;
use sea_orm::{entity::prelude::*, ActiveValue::Set, FromQueryResult, TransactionTrait};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use uuid::Uuid;

pub mod account {
    use super::*;

    #[derive(Clone, Debug, PartialEq, DeriveEntityModel)]
    #[sea_orm(table_name = "accounts")]
    pub struct Model {
        #[sea_orm(primary_key)]
        pub id: i64,
        pub username: String,
        pub password_hash: String,
        pub role: String,
        pub name: String,
        pub address: String,
        pub balance: Decimal,
        pub credit_level: u8,
        pub credit_limit: Decimal,
    }

    #[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
    pub enum Relation {}

    impl ActiveModelBehavior for ActiveModel {}
}

#[derive(Serialize, FromQueryResult)]
pub struct User {
    pub id: i64,
    pub username: String,
    pub name: String,
    pub role: String,
    pub address: String,
    pub balance: Decimal,
    pub credit_level: u8,
    pub credit_limit: Decimal,
}

impl From<account::Model> for User {
    fn from(a: account::Model) -> Self {
        Self {
            id: a.id,
            username: a.username,
            name: a.name,
            role: a.role,
            address: a.address,
            balance: a.balance,
            credit_level: a.credit_level,
            credit_limit: a.credit_limit,
        }
    }
}

#[derive(Serialize)]
struct Session {
    user: Option<User>,
    discount_percent: Option<u8>,
}

impl Session {
    fn new(user: Option<User>) -> Self {
        let discount_percent = user
            .as_ref()
            .filter(|u| u.role == "customer")
            .map(|u| discount(u.credit_level));
        Self {
            user,
            discount_percent,
        }
    }
}

fn digest(token: &str) -> String {
    format!("{:x}", Sha256::digest(token.as_bytes()))
}

fn token(headers: &HeaderMap) -> Option<&str> {
    let cookie = headers.get(header::COOKIE)?.to_str().ok()?;
    let token = cookie
        .split(';')
        .find_map(|part| part.trim().strip_prefix("paper_session="))?;
    Uuid::parse_str(token).ok().map(|_| token)
}

async fn session_user(state: &App, headers: &HeaderMap) -> Result<Option<User>, ApiError> {
    let Some(token) = token(headers) else {
        return Ok(None);
    };
    row(&state.db, "SELECT a.id,a.username,a.role,a.name,a.address,a.balance,a.credit_level,a.credit_limit
        FROM sessions s JOIN accounts a ON a.id=s.account_id WHERE s.token_hash=? AND s.expires_at>CURRENT_TIMESTAMP",
        vec![digest(token).into()]).await
}

pub async fn user(state: &App, headers: &HeaderMap, role: &str) -> Result<User, ApiError> {
    let user = session_user(state, headers)
        .await?
        .ok_or(ApiError(StatusCode::UNAUTHORIZED, "请先登录。"))?;
    if user.role != role {
        return Err(ApiError(StatusCode::FORBIDDEN, "当前账号无权执行此操作。"));
    }
    Ok(user)
}

async fn session(State(state): State<App>, headers: HeaderMap) -> Api<Session> {
    Ok(Json(Session::new(session_user(&state, &headers).await?)))
}

pub fn username(value: &str) -> Result<String, ApiError> {
    let value = value.trim().to_ascii_lowercase();
    if !(3..=32).contains(&value.len())
        || !value
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
    {
        return Err(ApiError::invalid(
            "账号须为 3–32 位英文字母、数字、下划线或连字符。",
        ));
    }
    Ok(value)
}

static PASSWORD_WORKERS: tokio::sync::Semaphore = tokio::sync::Semaphore::const_new(4);

async fn password_job<T: Send + 'static>(
    job: impl FnOnce() -> T + Send + 'static,
) -> Result<T, ApiError> {
    let permit = tokio::time::timeout(
        std::time::Duration::from_secs(3),
        PASSWORD_WORKERS.acquire(),
    )
    .await
    .map_err(|_| ApiError::unavailable())?
    .map_err(|_| ApiError::unavailable())?;
    tokio::task::spawn_blocking(move || {
        let _permit = permit;
        job()
    })
    .await
    .map_err(|_| ApiError::internal())
}

pub async fn password_hash(password: String) -> Result<String, ApiError> {
    if password.len() < 8 || password.len() > 128 {
        return Err(ApiError::invalid("密码长度须为 8–128 字节。"));
    }
    password_job(move || {
        Argon2::default()
            .hash_password(password.as_bytes(), &SaltString::generate(&mut OsRng))
            .map(|result| result.to_string())
            .map_err(|_| ApiError::internal())
    })
    .await?
}

pub async fn create_account(
    db: &impl ConnectionTrait,
    username: String,
    password_hash: String,
    name: String,
    address: String,
    role: &str,
) -> Result<account::Model, ApiError> {
    Ok(account::ActiveModel {
        username: Set(username),
        password_hash: Set(password_hash),
        name: Set(name),
        address: Set(address),
        role: Set(role.to_owned()),
        ..Default::default()
    }
    .insert(db)
    .await?)
}

fn cookie(state: &App, value: &str, max_age: u32) -> HeaderMap {
    let secure = if state.secure_cookie { "; Secure" } else { "" };
    let value = format!(
        "paper_session={value}; Path=/; HttpOnly; SameSite=Strict; Max-Age={max_age}{secure}"
    );
    let mut headers = HeaderMap::new();
    headers.insert(
        header::SET_COOKIE,
        HeaderValue::from_str(&value).expect("valid session cookie"),
    );
    headers.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    headers
}

async fn start_session(
    state: &App,
    headers: &HeaderMap,
    account: account::Model,
) -> Result<(HeaderMap, Json<Session>), ApiError> {
    let new_token = Uuid::new_v4().to_string();
    let tx = state.db.begin().await?;
    if let Some(previous) = token(headers) {
        tx.execute(stmt(
            "DELETE FROM sessions WHERE token_hash=?",
            vec![digest(previous).into()],
        ))
        .await?;
    }
    tx.execute(stmt("INSERT INTO sessions (token_hash,account_id,expires_at) VALUES (?,?,NOW()+INTERVAL 12 HOUR)",
        vec![digest(&new_token).into(), account.id.into()])).await?;
    tx.commit().await?;
    Ok((
        cookie(state, &new_token, 43_200),
        Json(Session::new(Some(account.into()))),
    ))
}

#[derive(Deserialize)]
struct Login {
    username: String,
    password: String,
    expected_role: Option<String>,
}

async fn login(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<Login>,
) -> Result<(HeaderMap, Json<Session>), ApiError> {
    let invalid = || ApiError(StatusCode::UNAUTHORIZED, "账号或密码不正确。");
    if input.password.len() > 128 {
        return Err(invalid());
    }
    let account = account::Entity::find()
        .filter(account::Column::Username.eq(username(&input.username).map_err(|_| invalid())?))
        .one(&state.db)
        .await?
        .ok_or_else(invalid)?;
    let hash = account.password_hash.clone();
    let valid = password_job(move || {
        PasswordHash::new(&hash).is_ok_and(|hash| {
            Argon2::default()
                .verify_password(input.password.as_bytes(), &hash)
                .is_ok()
        })
    })
    .await?;
    if !valid {
        return Err(invalid());
    }
    let required = match input.expected_role.as_deref() {
        Some("customer") => Some(("customer", "请使用读者账号继续。")),
        Some("staff") => Some(("staff", "请使用员工账号进入工作台。")),
        Some("supplier") => Some(("supplier", "请使用供应商账号进入供货目录。")),
        Some(_) => return Err(ApiError::invalid("登录入口无效。")),
        None => None,
    };
    if let Some((role, message)) = required {
        if account.role != role {
            return Err(ApiError(StatusCode::FORBIDDEN, message));
        }
    }
    start_session(&state, &headers, account).await
}

#[derive(Deserialize)]
struct Register {
    username: String,
    password: String,
    name: String,
    address: String,
}

async fn register(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<Register>,
) -> Result<(HeaderMap, Json<Session>), ApiError> {
    let account = create_account(
        &state.db,
        username(&input.username)?,
        password_hash(input.password).await?,
        field(&input.name, 80, true)?,
        field(&input.address, 240, true)?,
        "customer",
    )
    .await?;
    start_session(&state, &headers, account).await
}

async fn logout(
    State(state): State<App>,
    headers: HeaderMap,
) -> Result<(HeaderMap, Json<Message>), ApiError> {
    if let Some(token) = token(&headers) {
        state
            .db
            .execute(stmt(
                "DELETE FROM sessions WHERE token_hash=?",
                vec![digest(token).into()],
            ))
            .await?;
    }
    Ok((
        cookie(&state, "", 0),
        Json(Message {
            message: "已退出登录。",
        }),
    ))
}

#[derive(Deserialize)]
struct Profile {
    name: String,
    address: String,
}

async fn profile(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<Profile>,
) -> Api<Session> {
    let user = user(&state, &headers, "customer").await?;
    let mut model: account::ActiveModel = account::Entity::find_by_id(user.id)
        .one(&state.db)
        .await?
        .ok_or(ApiError::missing("找不到该客户。"))?
        .into();
    model.name = Set(field(&input.name, 80, true)?);
    model.address = Set(field(&input.address, 240, true)?);
    let updated = model.update(&state.db).await?;
    Ok(Json(Session::new(Some(updated.into()))))
}

pub async fn provision_staff(
    db: &DatabaseConnection,
    name: &str,
    password: &str,
) -> Result<(), Box<dyn std::error::Error>> {
    let new_user = username(name).map_err(|error| error.1)?;
    if account::Entity::find()
        .filter(account::Column::Username.eq(&new_user))
        .one(db)
        .await?
        .is_none()
    {
        let hash = password_hash(password.to_owned())
            .await
            .map_err(|error| error.1)?;
        create_account(
            db,
            new_user,
            hash,
            "书店管理员".into(),
            String::new(),
            "staff",
        )
        .await
        .map_err(|error| error.1)?;
    }
    Ok(())
}

pub fn routes() -> Router<App> {
    Router::new()
        .route("/session", get(session))
        .route("/login", post(login))
        .route("/register", post(register))
        .route("/logout", post(logout))
        .route("/profile", post(profile))
}
