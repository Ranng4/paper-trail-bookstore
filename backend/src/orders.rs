use crate::{auth, discount, field, row, rows, stmt, Api, ApiError, App, Saved};
use axum::{
    extract::State,
    http::HeaderMap,
    routing::{get, post},
    Json, Router,
};
use rust_decimal::{Decimal, RoundingStrategy};
use sea_orm::{ConnectionTrait, FromQueryResult, TransactionTrait};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, HashMap};
use uuid::Uuid;

#[derive(Deserialize)]
struct Checkout {
    request_id: UuidInput,
    address: String,
    items: Vec<CheckoutItem>,
    quote_token: Option<String>,
}

#[derive(Deserialize)]
#[serde(transparent)]
struct UuidInput(String);

#[derive(Deserialize)]
struct CheckoutItem {
    book_id: i64,
    quantity: i32,
}

#[derive(FromQueryResult)]
struct Credit {
    credit_level: u8,
}

#[derive(FromQueryResult)]
pub struct Id {
    pub id: i64,
}

#[derive(FromQueryResult)]
struct LineBook {
    title: String,
    price: Decimal,
    stock: i32,
}

#[derive(Serialize)]
struct QuotedLine {
    book_id: i64,
    title: String,
    price: Decimal,
    quantity: i32,
    backorder: i32,
}

#[derive(Serialize)]
struct Quote {
    token: String,
    lines: Vec<QuotedLine>,
    discount_percent: u8,
    subtotal: Decimal,
    total: Decimal,
}

fn checkout_items(input: Vec<CheckoutItem>) -> Result<BTreeMap<i64, i32>, ApiError> {
    if !(1..=30).contains(&input.len()) {
        return Err(ApiError::invalid("每笔订单请选择 1–30 种书。"));
    }
    let mut items = BTreeMap::new();
    for item in input {
        if !(1..=999).contains(&item.quantity)
            || items.insert(item.book_id, item.quantity).is_some()
        {
            return Err(ApiError::invalid("每种书请选择 1–999 册。"));
        }
    }
    Ok(items)
}

async fn checkout_quote(
    db: &impl ConnectionTrait,
    items: BTreeMap<i64, i32>,
    discount_percent: u8,
    lock: bool,
) -> Result<Quote, ApiError> {
    let sql = if lock {
        "SELECT title,price,stock FROM books WHERE id=? FOR SHARE"
    } else {
        "SELECT title,price,stock FROM books WHERE id=?"
    };
    let mut lines = Vec::with_capacity(items.len());
    let mut subtotal = Decimal::ZERO;
    let mut digest = Sha256::new();
    digest.update([discount_percent]);
    for (book_id, quantity) in items {
        let book: LineBook = row(db, sql, vec![book_id.into()])
            .await?
            .ok_or(ApiError::missing(
                "购物袋包含已下架的书，请返回购物袋移除对应书目。",
            ))?;
        let backorder = (quantity - book.stock).max(0);
        subtotal += book.price * Decimal::from(quantity);
        digest.update(format!(
            "{book_id}:{quantity}:{}:{backorder}\n",
            book.price.normalize()
        ));
        lines.push(QuotedLine {
            book_id,
            title: book.title,
            price: book.price,
            quantity,
            backorder,
        });
    }
    if subtotal > Decimal::new(999_999_999_999, 2) {
        return Err(ApiError::invalid(
            "订单金额超过单笔限额，请减少数量或分开下单。",
        ));
    }
    let total = (subtotal * Decimal::new(i64::from(100 - discount_percent), 2))
        .round_dp_with_strategy(2, RoundingStrategy::MidpointAwayFromZero);
    Ok(Quote {
        token: format!("{:x}", digest.finalize()),
        lines,
        discount_percent,
        subtotal,
        total,
    })
}

#[derive(Deserialize)]
struct Preview {
    items: Vec<CheckoutItem>,
}

async fn preview(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<Preview>,
) -> Api<Quote> {
    let user = auth::user(&state, &headers, "customer").await?;
    let tx = state.db.begin().await?;
    let quote = checkout_quote(
        &tx,
        checkout_items(input.items)?,
        discount(user.credit_level),
        false,
    )
    .await?;
    tx.commit().await?;
    Ok(Json(quote))
}

async fn checkout(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<Checkout>,
) -> Api<Saved> {
    let user = auth::user(&state, &headers, "customer").await?;
    let address = field(&input.address, 240, true)?;
    let request_id = Uuid::parse_str(&input.request_id.0)
        .map_err(|_| ApiError::invalid("订单请求无效，请重新提交。"))?
        .to_string();
    let items = checkout_items(input.items)?;

    let tx = state.db.begin().await?;
    let customer: Credit = row(
        &tx,
        "SELECT credit_level FROM accounts WHERE id=? AND role='customer' FOR UPDATE",
        vec![user.id.into()],
    )
    .await?
    .ok_or(ApiError::missing("找不到该客户。"))?;
    if let Some(existing) = row::<Id, _>(
        &tx,
        "SELECT id FROM orders WHERE customer_id=? AND request_id=?",
        vec![user.id.into(), request_id.clone().into()],
    )
    .await?
    {
        tx.commit().await?;
        return Ok(Json(Saved { id: existing.id }));
    }
    let quote = checkout_quote(&tx, items, discount(customer.credit_level), true).await?;
    if input
        .quote_token
        .as_ref()
        .is_some_and(|token| token != &quote.token)
    {
        return Err(ApiError::conflict(
            "价格、优惠或供货情况有变动，请核对更新后的订单。",
        ));
    }
    let order_id = tx
        .execute(stmt(
            "INSERT INTO orders (customer_id,request_id,address,discount_percent,subtotal,total) VALUES (?,?,?,?,?,?)",
            vec![
                user.id.into(),
                request_id.into(),
                address.into(),
                quote.discount_percent.into(), quote.subtotal.into(), quote.total.into(),
            ],
        ))
        .await?
        .last_insert_id() as i64;
    for line in quote.lines {
        tx.execute(stmt("INSERT INTO order_lines (order_id,book_id,book_title,quantity,unit_price) VALUES (?,?,?,?,?)",
            vec![order_id.into(), line.book_id.into(), line.title.into(), line.quantity.into(), line.price.into()])).await?;
    }
    tx.commit().await?;
    Ok(Json(Saved { id: order_id }))
}

#[derive(Serialize, FromQueryResult)]
struct Order {
    id: i64,
    customer_id: i64,
    customer_name: String,
    address: String,
    discount_percent: u8,
    subtotal: Decimal,
    total: Decimal,
    status: String,
    fulfillment: String,
    created_at: String,
    carrier: Option<String>,
    tracking_no: Option<String>,
    shipped_at: Option<String>,
}

#[derive(Serialize, FromQueryResult)]
struct OrderLine {
    order_id: i64,
    book_id: i64,
    book_title: String,
    quantity: i32,
    unit_price: Decimal,
}

#[derive(Serialize)]
struct OrderDetail {
    #[serde(flatten)]
    order: Order,
    items: Vec<OrderLine>,
}

async fn get_orders(state: &App, customer_id: Option<i64>) -> Result<Vec<OrderDetail>, ApiError> {
    let tx = state.db.begin().await?;
    let (condition, values) = customer_id.map_or(("", vec![]), |id| {
        (" WHERE o.customer_id=?", vec![id.into()])
    });
    let orders: Vec<Order> = rows(&tx, format!("SELECT o.id,o.customer_id,o.customer_name,o.address,o.discount_percent,o.subtotal,o.total,
        o.status,o.fulfillment,o.carrier,o.tracking_no,CAST(o.created_at AS CHAR) AS created_at,
        CAST(o.shipped_at AS CHAR) AS shipped_at FROM v_order_status o{condition} ORDER BY o.id DESC"), values.clone()).await?;
    let items: Vec<OrderLine> = rows(
        &tx,
        format!(
            "SELECT l.* FROM order_lines l JOIN orders o ON o.id=l.order_id{condition}
        ORDER BY l.order_id,l.book_id"
        ),
        values,
    )
    .await?;
    tx.commit().await?;
    let mut by_order = HashMap::<i64, Vec<_>>::new();
    for item in items {
        by_order.entry(item.order_id).or_default().push(item);
    }
    Ok(orders
        .into_iter()
        .map(|order| OrderDetail {
            items: by_order.remove(&order.id).unwrap_or_default(),
            order,
        })
        .collect())
}

async fn history(State(state): State<App>, headers: HeaderMap) -> Api<Vec<OrderDetail>> {
    let user = auth::user(&state, &headers, "customer").await?;
    Ok(Json(get_orders(&state, Some(user.id)).await?))
}

async fn desk_orders(State(state): State<App>, headers: HeaderMap) -> Api<Vec<OrderDetail>> {
    auth::user(&state, &headers, "staff").await?;
    Ok(Json(get_orders(&state, None).await?))
}

#[derive(Deserialize)]
struct Shipment {
    carrier: String,
    tracking_no: String,
}

async fn ship(
    State(state): State<App>,
    headers: HeaderMap,
    axum::extract::Path(id): axum::extract::Path<i64>,
    Json(input): Json<Shipment>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    state
        .db
        .execute(stmt(
            "CALL ship_order(?,?,?)",
            vec![
                id.into(),
                field(&input.carrier, 80, true)?.into(),
                field(&input.tracking_no, 100, true)?.into(),
            ],
        ))
        .await?;
    Ok(Json(Saved { id }))
}

#[derive(Serialize, FromQueryResult)]
struct Ledger {
    id: i64,
    order_id: Option<i64>,
    amount: Decimal,
    balance_after: Decimal,
    created_at: String,
}

async fn ledger(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Ledger>> {
    let user = auth::user(&state, &headers, "customer").await?;
    Ok(Json(
        rows(
            &state.db,
            "SELECT id,order_id,amount,balance_after,CAST(created_at AS CHAR) AS created_at
        FROM balance_entries WHERE account_id=? ORDER BY id DESC",
            vec![user.id.into()],
        )
        .await?,
    ))
}

pub fn routes() -> Router<App> {
    Router::new()
        .route("/orders", get(history).post(checkout))
        .route("/orders/preview", post(preview))
        .route("/ledger", get(ledger))
        .route("/staff/orders", get(desk_orders))
        .route("/staff/orders/{id}/ship", post(ship))
}
