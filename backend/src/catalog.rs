use crate::{auth, field, row, rows, stmt, Api, ApiError, App, Saved};
use axum::{
    extract::{Path, Query, State},
    http::HeaderMap,
    routing::get,
    Json, Router,
};
use rust_decimal::Decimal;
use sea_orm::{ConnectionTrait, DatabaseConnection, FromQueryResult, TransactionTrait, Value};
use serde::{Deserialize, Serialize};
use std::str::FromStr;

#[derive(Serialize, FromQueryResult)]
pub struct Book {
    pub id: i64,
    pub book_no: String,
    pub title: String,
    pub publisher: String,
    pub category: String,
    pub price: Decimal,
    pub summary: String,
    pub cover_style: String,
    pub cover_url: String,
    pub stock: i32,
    pub author_text: String,
}

#[derive(Serialize, FromQueryResult)]
struct Category {
    category: String,
    count: i64,
}

#[derive(Deserialize, Default)]
struct Browse {
    q: Option<String>,
    category: Option<String>,
    field: Option<String>,
    sort: Option<String>,
    in_stock: Option<bool>,
    author_position: Option<u8>,
    page: Option<u32>,
}

#[derive(Serialize)]
struct Catalog {
    books: Vec<Book>,
    total: i64,
    categories: Vec<Category>,
    featured: Option<Book>,
    page: u32,
}

#[derive(FromQueryResult)]
struct Count {
    count: i64,
}

async fn browse(State(state): State<App>, Query(input): Query<Browse>) -> Api<Catalog> {
    let mut conditions = vec!["1=1"];
    let mut values: Vec<Value> = vec![];
    if let Some(category) = input.category.filter(|value| !value.is_empty()) {
        conditions.push("b.category=?");
        values.push(field(&category, 40, true)?.into());
    }
    if input.in_stock == Some(true) {
        conditions.push("b.stock>0");
    }
    if let Some(query) = input.q.filter(|value| !value.trim().is_empty()) {
        let query = field(&query, 120, true)?
            .replace('!', "!!")
            .replace('%', "!%")
            .replace('_', "!_");
        let term = format!("%{query}%");
        let author = "EXISTS (SELECT 1 FROM book_authors a WHERE a.book_id=b.id AND a.name LIKE ? ESCAPE '!')";
        let keyword = "EXISTS (SELECT 1 FROM book_keywords k WHERE k.book_id=b.id AND k.keyword LIKE ? ESCAPE '!')";
        let selected = match input.field.as_deref() {
            Some("book_no") => "b.book_no LIKE ? ESCAPE '!'",
            Some("title") => "b.title LIKE ? ESCAPE '!'",
            Some("publisher") => "b.publisher LIKE ? ESCAPE '!'",
            Some("author") => match input.author_position {
                Some(position @ 1..=4) => {
                    values.push(term.clone().into());
                    values.push(position.into());
                    conditions.push("EXISTS (SELECT 1 FROM book_authors a WHERE a.book_id=b.id AND a.name LIKE ? ESCAPE '!' AND a.position=?)");
                    ""
                }
                _ => author,
            },
            Some("keyword") => keyword,
            _ => {
                values.extend((0..4).map(|_| term.clone().into()));
                "(b.book_no LIKE ? ESCAPE '!' OR b.title LIKE ? ESCAPE '!' OR b.publisher LIKE ? ESCAPE '!'
                 OR EXISTS (SELECT 1 FROM book_authors a WHERE a.book_id=b.id AND a.name LIKE ? ESCAPE '!')
                 OR EXISTS (SELECT 1 FROM book_keywords k WHERE k.book_id=b.id AND k.keyword LIKE ? ESCAPE '!'))"
            }
        };
        if !selected.is_empty() {
            conditions.push(selected);
            values.push(term.into());
        }
    }
    let order = match input.sort.as_deref() {
        Some("price_asc") => "b.price ASC,b.id",
        Some("price_desc") => "b.price DESC,b.id",
        Some("newest") => "b.id DESC",
        _ => "b.id ASC",
    };
    let filter = conditions.join(" AND ");
    let count = row::<Count, _>(
        &state.db,
        format!("SELECT COUNT(*) AS count FROM v_book_catalog b WHERE {filter}"),
        values.clone(),
    )
    .await?
    .map_or(0, |value| value.count);
    let page = input
        .page
        .unwrap_or(1)
        .clamp(1, (((count + 11) / 12) as u32).max(1));
    values.push((i64::from(page - 1) * 12).into());
    let books = rows(
        &state.db,
        format!(
            "SELECT b.* FROM v_book_catalog b WHERE {filter} ORDER BY {order} LIMIT 12 OFFSET ?"
        ),
        values,
    )
    .await?;
    let categories = rows(
        &state.db,
        "SELECT category,COUNT(*) AS count FROM books GROUP BY category ORDER BY MIN(id)",
        vec![],
    )
    .await?;
    let featured = row(
        &state.db,
        "SELECT * FROM v_book_catalog ORDER BY (book_no='9787040591255') DESC,id LIMIT 1",
        vec![],
    )
    .await?;
    Ok(Json(Catalog {
        books,
        total: count,
        categories,
        featured,
        page,
    }))
}

#[derive(Serialize, FromQueryResult)]
struct Author {
    name: String,
}
#[derive(Serialize, FromQueryResult)]
struct Keyword {
    keyword: String,
}
#[derive(Serialize, FromQueryResult)]
struct Volume {
    title: String,
}
#[derive(Serialize, FromQueryResult)]
struct Details {
    contents: Option<String>,
    min_stock: i32,
    shelf: String,
}

#[derive(Serialize)]
struct BookDetail {
    #[serde(flatten)]
    book: Book,
    contents: Option<String>,
    authors: Vec<String>,
    keywords: Vec<String>,
    volumes: Vec<String>,
    min_stock: Option<i32>,
    shelf: Option<String>,
}

async fn detail(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
) -> Api<BookDetail> {
    let book = row(
        &state.db,
        "SELECT * FROM v_book_catalog WHERE id=?",
        vec![id.into()],
    )
    .await?
    .ok_or(ApiError::missing("找不到这本书。"))?;
    let detail: Details = row(
        &state.db,
        "SELECT contents,min_stock,shelf FROM books WHERE id=?",
        vec![id.into()],
    )
    .await?
    .ok_or(ApiError::missing("找不到这本书。"))?;
    let authors = rows::<Author, _>(
        &state.db,
        "SELECT name FROM book_authors WHERE book_id=? ORDER BY position",
        vec![id.into()],
    )
    .await?;
    let keywords = rows::<Keyword, _>(
        &state.db,
        "SELECT keyword FROM book_keywords WHERE book_id=? ORDER BY position",
        vec![id.into()],
    )
    .await?;
    let volumes = rows::<Volume, _>(
        &state.db,
        "SELECT title FROM book_volumes WHERE book_id=? ORDER BY volume_no",
        vec![id.into()],
    )
    .await?;
    let staff = match auth::user(&state, &headers, "staff").await {
        Ok(_) => true,
        Err(error) if error.0.is_server_error() => return Err(error),
        Err(_) => false,
    };
    Ok(Json(BookDetail {
        book,
        contents: detail.contents,
        authors: authors.into_iter().map(|a| a.name).collect(),
        keywords: keywords.into_iter().map(|k| k.keyword).collect(),
        volumes: volumes.into_iter().map(|v| v.title).collect(),
        min_stock: staff.then_some(detail.min_stock),
        shelf: staff.then_some(detail.shelf),
    }))
}

#[derive(Deserialize)]
pub struct BookInput {
    pub book_no: String,
    pub title: String,
    pub publisher: String,
    pub category: String,
    pub price: String,
    pub summary: String,
    pub contents: String,
    pub cover_style: String,
    pub initial_stock: i32,
    pub min_stock: i32,
    pub shelf: String,
    pub authors: Vec<String>,
    pub keywords: Vec<String>,
    pub volumes: Vec<String>,
}

pub fn cover_styles() -> [&'static str; 8] {
    [
        "ink", "fern", "ochre", "brick", "plum", "blue", "sand", "slate",
    ]
}

pub fn money(amount: &str, max: Decimal) -> Result<Decimal, ApiError> {
    let price =
        Decimal::from_str(amount.trim()).map_err(|_| ApiError::invalid("请输入有效的金额。"))?;
    if price <= Decimal::ZERO || price > max || price.scale() > 2 {
        return Err(ApiError::invalid(
            "金额须大于零且最多保留两位小数，请检查金额范围。",
        ));
    }
    Ok(price)
}

pub fn book_number(value: &str) -> Result<String, ApiError> {
    let value = value.trim().to_ascii_uppercase();
    if value.is_empty()
        || value.len() > 32
        || !value
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-')
    {
        return Err(ApiError::invalid(
            "书号限 32 位，只能包含字母、数字和连字符。",
        ));
    }
    Ok(value)
}

async fn save_book(
    db: &impl ConnectionTrait,
    id: Option<i64>,
    input: BookInput,
) -> Result<i64, ApiError> {
    if !cover_styles().contains(&input.cover_style.as_str())
        || !(0..=100_000).contains(&input.initial_stock)
        || !(0..=100_000).contains(&input.min_stock)
        || !(1..=4).contains(&input.authors.len())
        || input.keywords.len() > 10
        || input.volumes.len() > 50
    {
        return Err(ApiError::invalid(
            "请检查库存范围、封面、作者（1–4 位）、关键词（最多 10 个）和分册（最多 50 册）。",
        ));
    }
    let fields: Vec<Value> = vec![
        field(&input.title, 120, true)?.into(),
        field(&input.publisher, 100, true)?.into(),
        field(&input.category, 40, true)?.into(),
        money(&input.price, Decimal::new(99_999_999, 2))?.into(),
        field(&input.summary, 800, false)?.into(),
        field(&input.contents, 6_000, false)?.into(),
        input.cover_style.into(),
        input.min_stock.into(),
        field(&input.shelf, 40, false)?.into(),
    ];
    let id = match id {
        Some(id) => {
            let existing = row::<Book, _>(
                db,
                "SELECT b.*, '' AS author_text FROM books b WHERE b.id=? FOR UPDATE",
                vec![id.into()],
            )
            .await?
            .ok_or(ApiError::missing("找不到这本书。"))?;
            if existing.book_no != book_number(&input.book_no)? {
                return Err(ApiError::invalid("已入册的书号须保持一致。"));
            }
            let mut values = fields;
            values.push(id.into());
            db.execute(stmt("UPDATE books SET title=?,publisher=?,category=?,price=?,summary=?,contents=?,cover_style=?,min_stock=?,shelf=? WHERE id=?", values)).await?;
            for sql in [
                "DELETE FROM book_authors WHERE book_id=?",
                "DELETE FROM book_keywords WHERE book_id=?",
                "DELETE FROM book_volumes WHERE book_id=?",
            ] {
                db.execute(stmt(sql, vec![id.into()])).await?;
            }
            id
        }
        None => {
            let mut values = fields;
            values.push(book_number(&input.book_no)?.into());
            values.push(input.initial_stock.into());
            db.execute(stmt("INSERT INTO books (title,publisher,category,price,summary,contents,cover_style,min_stock,shelf,book_no,stock)
                VALUES (?,?,?,?,?,?,?,?,?,?,?)", values)).await?.last_insert_id() as i64
        }
    };
    for (items, sql, max) in [
        (
            input.authors,
            "INSERT INTO book_authors (book_id,position,name) VALUES (?,?,?)",
            80,
        ),
        (
            input.keywords,
            "INSERT INTO book_keywords (book_id,position,keyword) VALUES (?,?,?)",
            40,
        ),
        (
            input.volumes,
            "INSERT INTO book_volumes (book_id,volume_no,title) VALUES (?,?,?)",
            120,
        ),
    ] {
        for (index, value) in items.into_iter().enumerate() {
            db.execute(stmt(
                sql,
                vec![
                    id.into(),
                    (index as i32 + 1).into(),
                    field(&value, max, true)?.into(),
                ],
            ))
            .await?;
        }
    }
    Ok(id)
}

async fn create(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<BookInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    let tx = state.db.begin().await?;
    let id = save_book(&tx, None, input).await?;
    tx.commit().await?;
    Ok(Json(Saved { id }))
}

async fn update(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
    Json(input): Json<BookInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    let tx = state.db.begin().await?;
    save_book(&tx, Some(id), input).await?;
    tx.commit().await?;
    Ok(Json(Saved { id }))
}

pub fn routes() -> Router<App> {
    Router::new()
        .route("/books", get(browse).post(create))
        .route("/books/{id}", get(detail).put(update))
}

pub async fn seed(db: &DatabaseConnection) -> Result<(), Box<dyn std::error::Error>> {
    use auth::account;
    use sea_orm::{ColumnTrait, EntityTrait, QueryFilter};
    if account::Entity::find()
        .filter(account::Column::Username.eq("desk"))
        .one(db)
        .await?
        .is_some()
    {
        return Ok(());
    }
    let hashes = tokio::try_join!(
        auth::password_hash("DeskDemo246".into()),
        auth::password_hash("ReadDemo246".into()),
        auth::password_hash("ReadDemo246".into()),
        auth::password_hash("SupplyDemo246".into()),
        auth::password_hash("SupplyDemo246".into())
    )
    .map_err(|error| error.1)?;
    let tx = db.begin().await?;
    for (username, hash, name, address, role) in [
        ("desk", hashes.0, "书店管理员", "", "staff"),
        (
            "reader",
            hashes.1,
            "林书宁",
            "武汉市洪山区珞喻路 1037 号",
            "customer",
        ),
        (
            "reader2",
            hashes.2,
            "周砚青",
            "武汉市武昌区昙华林 18 号",
            "customer",
        ),
        ("supply", hashes.3, "青岚出版发行", "", "supplier"),
        ("supply2", hashes.4, "未名图书发行社", "", "supplier"),
    ] {
        auth::create_account(
            &tx,
            username.into(),
            hash,
            name.into(),
            address.into(),
            role,
        )
        .await
        .map_err(|e| e.1)?;
    }
    for statement in include_str!("../../database/demo.sql")
        .split(';')
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        tx.execute_unprepared(statement).await?;
    }
    tx.commit().await?;
    Ok(())
}
