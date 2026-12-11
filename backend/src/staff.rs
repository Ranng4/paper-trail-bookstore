use crate::{
    auth,
    catalog::{book_number, money, Book},
    field,
    orders::Id,
    row, rows, stmt, Api, ApiError, App, Saved,
};
use axum::{
    extract::{Path, State},
    http::HeaderMap,
    routing::{get, post, put},
    Json, Router,
};
use rust_decimal::Decimal;
use sea_orm::{ConnectionTrait, FromQueryResult, TransactionTrait};
use serde::{Deserialize, Serialize};

#[derive(Serialize, FromQueryResult)]
struct StockBook {
    #[sea_orm(nested)]
    #[serde(flatten)]
    book: Book,
    shelf: String,
    min_stock: i32,
}

async fn inventory(State(state): State<App>, headers: HeaderMap) -> Api<Vec<StockBook>> {
    auth::user(&state, &headers, "staff").await?;
    Ok(Json(
        rows(
            &state.db,
            "SELECT * FROM v_book_catalog ORDER BY id",
            vec![],
        )
        .await?,
    ))
}

#[derive(Serialize, FromQueryResult)]
struct Movement {
    id: i64,
    quantity_delta: i32,
    stock_after: i32,
    created_at: String,
}

async fn movements(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
) -> Api<Vec<Movement>> {
    auth::user(&state, &headers, "staff").await?;
    Ok(Json(
        rows(
            &state.db,
            "SELECT id,quantity_delta,stock_after,CAST(created_at AS CHAR) AS created_at
        FROM inventory_movements WHERE book_id=? ORDER BY id DESC",
            vec![id.into()],
        )
        .await?,
    ))
}

#[derive(Deserialize)]
struct StockInput {
    delta: i32,
}

async fn adjust_stock(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
    Json(input): Json<StockInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    if input.delta == 0 || !(-100_000..=100_000).contains(&input.delta) {
        return Err(ApiError::invalid(
            "库存变动须为非零整数，单次最多 100000 册。",
        ));
    }
    let result = state
        .db
        .execute(stmt(
            "UPDATE books SET stock=stock+? WHERE id=? AND stock+? BETWEEN 0 AND 2147483647",
            vec![input.delta.into(), id.into(), input.delta.into()],
        ))
        .await?;
    if result.rows_affected() == 0 {
        return Err(ApiError::conflict("书目不存在或调整后的库存超出范围。"));
    }
    Ok(Json(Saved { id }))
}

#[derive(Serialize, FromQueryResult)]
struct Shortage {
    book_id: i64,
    book_no: String,
    title: String,
    publisher: String,
    stock: i32,
    min_stock: i32,
    supplier_id: Option<i64>,
    preferred_supplier_id: Option<i64>,
    quantity: i64,
    manual_quantity: i32,
    pending_quantity: i64,
    incoming_quantity: i64,
    registered_at: Option<String>,
}

async fn shortages(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Shortage>> {
    auth::user(&state, &headers, "staff").await?;
    Ok(Json(rows(&state.db, "SELECT book_id,book_no,title,publisher,stock,min_stock,supplier_id,preferred_supplier_id,
        CAST(quantity AS SIGNED) AS quantity,manual_quantity,pending_quantity,
        CAST(incoming_quantity AS SIGNED) AS incoming_quantity,CAST(registered_at AS CHAR) AS registered_at
        FROM v_shortages ORDER BY quantity DESC,book_id", vec![]).await?))
}

#[derive(Deserialize)]
struct ShortageInput {
    book_id: i64,
    supplier_id: Option<i64>,
    quantity: i32,
}

async fn register_shortage(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<ShortageInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    if !(1..=100_000).contains(&input.quantity) {
        return Err(ApiError::invalid("登记数量须在 1–100000 册之间。"));
    }
    let tx = state.db.begin().await?;
    row::<Id, _>(
        &tx,
        "SELECT id FROM books WHERE id=? FOR UPDATE",
        vec![input.book_id.into()],
    )
    .await?
    .ok_or(ApiError::missing("找不到这本书。"))?;
    if let Some(supplier) = input.supplier_id {
        row::<Id, _>(
            &tx,
            "SELECT id FROM suppliers WHERE id=?",
            vec![supplier.into()],
        )
        .await?
        .ok_or(ApiError::missing("找不到该供应商。"))?;
    }
    tx.execute(stmt("INSERT INTO manual_shortages (book_id,supplier_id,quantity) VALUES (?,?,?) AS incoming
        ON DUPLICATE KEY UPDATE supplier_id=incoming.supplier_id,quantity=incoming.quantity,registered_at=CURRENT_TIMESTAMP",
        vec![input.book_id.into(), input.supplier_id.into(), input.quantity.into()])).await?;
    tx.commit().await?;
    Ok(Json(Saved { id: input.book_id }))
}

#[derive(Serialize, FromQueryResult)]
struct Purchase {
    id: i64,
    book_id: i64,
    title: String,
    book_no: String,
    supplier_name: String,
    quantity: i32,
    unit_cost: Decimal,
    status: String,
    created_at: String,
    received_at: Option<String>,
}

async fn purchases(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Purchase>> {
    auth::user(&state, &headers, "staff").await?;
    Ok(Json(rows(&state.db, "SELECT p.id,p.book_id,b.title,b.book_no,s.name AS supplier_name,p.quantity,p.unit_cost,p.status,
        CAST(p.created_at AS CHAR) AS created_at,CAST(p.received_at AS CHAR) AS received_at
        FROM purchase_orders p JOIN books b ON b.id=p.book_id JOIN suppliers s ON s.id=p.supplier_id ORDER BY p.id DESC", vec![]).await?))
}

#[derive(Deserialize)]
struct PurchaseInput {
    book_id: i64,
    supplier_id: i64,
    quantity: i32,
}

#[derive(FromQueryResult)]
struct Available {
    cost: Decimal,
    available: i32,
}

async fn purchase(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<PurchaseInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    if !(1..=100_000).contains(&input.quantity) {
        return Err(ApiError::invalid("采购数量须在 1–100000 册之间。"));
    }
    let tx = state.db.begin().await?;
    row::<Id, _>(
        &tx,
        "SELECT id FROM books WHERE id=? FOR UPDATE",
        vec![input.book_id.into()],
    )
    .await?
    .ok_or(ApiError::missing("找不到这本书。"))?;
    let offer: Available = row(
        &tx,
        "SELECT o.cost,o.available FROM supplier_offers o JOIN books b ON b.book_no=o.book_no
        WHERE b.id=? AND o.supplier_id=? FOR UPDATE",
        vec![input.book_id.into(), input.supplier_id.into()],
    )
    .await?
    .ok_or(ApiError::missing("该供应商暂无此书的报价。"))?;
    if offer.available < input.quantity {
        return Err(ApiError::conflict("采购数量超过供应商可供数量。"));
    }
    tx.execute(stmt(
        "UPDATE supplier_offers o JOIN books b ON b.book_no=o.book_no SET o.available=o.available-?
        WHERE b.id=? AND o.supplier_id=?",
        vec![
            input.quantity.into(),
            input.book_id.into(),
            input.supplier_id.into(),
        ],
    ))
    .await?;
    let id = tx
        .execute(stmt(
            "INSERT INTO purchase_orders (book_id,supplier_id,quantity,unit_cost) VALUES (?,?,?,?)",
            vec![
                input.book_id.into(),
                input.supplier_id.into(),
                input.quantity.into(),
                offer.cost.into(),
            ],
        ))
        .await?
        .last_insert_id() as i64;
    tx.commit().await?;
    Ok(Json(Saved { id }))
}

async fn receive(State(state): State<App>, headers: HeaderMap, Path(id): Path<i64>) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    state
        .db
        .execute(stmt("CALL receive_purchase(?)", vec![id.into()]))
        .await?;
    Ok(Json(Saved { id }))
}

async fn customers(State(state): State<App>, headers: HeaderMap) -> Api<Vec<auth::User>> {
    auth::user(&state, &headers, "staff").await?;
    Ok(Json(
        rows(
            &state.db,
            "SELECT id,username,name,role,address,balance,credit_level,credit_limit
        FROM accounts WHERE role='customer' ORDER BY id DESC",
            vec![],
        )
        .await?,
    ))
}

#[derive(Deserialize)]
struct Deposit {
    amount: String,
}

async fn deposit(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
    Json(input): Json<Deposit>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    let amount = money(&input.amount, Decimal::new(100_000_000, 2))?;
    state
        .db
        .execute(stmt(
            "CALL credit_account(?,?)",
            vec![id.into(), amount.into()],
        ))
        .await?;
    Ok(Json(Saved { id }))
}

#[derive(Deserialize)]
struct CreditInput {
    level: u8,
    limit: String,
}

#[derive(FromQueryResult)]
struct Balance {
    balance: Decimal,
}

async fn credit(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
    Json(input): Json<CreditInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    if !(1..=5).contains(&input.level) {
        return Err(ApiError::invalid("请选择 1–5 级信用。"));
    }
    let limit = if matches!(input.level, 3 | 4) {
        money(&input.limit, Decimal::new(100_000_000, 2))?
    } else {
        Decimal::ZERO
    };
    let tx = state.db.begin().await?;
    let customer: Balance = row(
        &tx,
        "SELECT balance FROM accounts WHERE id=? AND role='customer' FOR UPDATE",
        vec![id.into()],
    )
    .await?
    .ok_or(ApiError::missing("找不到该客户。"))?;
    if input.level < 5 && customer.balance < -limit {
        return Err(ApiError::conflict("请先补足余额，再降低客户的信用额度。"));
    }
    tx.execute(stmt(
        "UPDATE accounts SET credit_level=?,credit_limit=? WHERE id=?",
        vec![input.level.into(), limit.into(), id.into()],
    ))
    .await?;
    tx.commit().await?;
    Ok(Json(Saved { id }))
}

#[derive(Serialize, FromQueryResult)]
struct Supplier {
    id: i64,
    name: String,
    contact: String,
    email: String,
    phone: String,
    username: String,
}

#[derive(Deserialize)]
struct SupplierInput {
    name: String,
    contact: String,
    email: String,
    phone: String,
    username: Option<String>,
    password: Option<String>,
}

async fn suppliers(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Supplier>> {
    auth::user(&state, &headers, "staff").await?;
    Ok(Json(
        rows(
            &state.db,
            "SELECT s.id,s.name,s.contact,s.email,s.phone,a.username FROM suppliers s
        JOIN accounts a ON a.id=s.account_id ORDER BY s.id",
            vec![],
        )
        .await?,
    ))
}

async fn save_supplier(state: &App, id: Option<i64>, input: SupplierInput) -> Api<Saved> {
    let name = field(&input.name, 100, true)?;
    let email = field(&input.email, 200, true)?;
    if !email.contains('@') || email.contains(char::is_whitespace) {
        return Err(ApiError::invalid("请填写有效的电子邮箱。"));
    }
    let mut values = vec![
        name.clone().into(),
        field(&input.contact, 80, true)?.into(),
        email.into(),
        field(&input.phone, 40, true)?.into(),
    ];
    let tx = state.db.begin().await?;
    let id = match id {
        Some(id) => {
            row::<Id, _>(
                &tx,
                "SELECT id FROM suppliers WHERE id=? FOR UPDATE",
                vec![id.into()],
            )
            .await?
            .ok_or(ApiError::missing("找不到该供应商。"))?;
            values.push(id.into());
            tx.execute(stmt(
                "UPDATE suppliers SET name=?,contact=?,email=?,phone=? WHERE id=?",
                values,
            ))
            .await?;
            tx.execute(stmt("UPDATE accounts a JOIN suppliers s ON a.id=s.account_id SET a.name=s.name WHERE s.id=?", vec![id.into()])).await?;
            id
        }
        None => {
            let username = auth::username(input.username.as_deref().unwrap_or_default())?;
            let hash = auth::password_hash(input.password.unwrap_or_default()).await?;
            let account =
                auth::create_account(&tx, username, hash, name, String::new(), "supplier").await?;
            values.push(account.id.into());
            tx.execute(stmt(
                "INSERT INTO suppliers (name,contact,email,phone,account_id) VALUES (?,?,?,?,?)",
                values,
            ))
            .await?
            .last_insert_id() as i64
        }
    };
    tx.commit().await?;
    Ok(Json(Saved { id }))
}

async fn new_supplier(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<SupplierInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    save_supplier(&state, None, input).await
}

async fn update_supplier(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
    Json(input): Json<SupplierInput>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    save_supplier(&state, Some(id), input).await
}

#[derive(Deserialize)]
struct OfferInput {
    book_no: String,
    title: String,
    publisher: String,
    cost: String,
    available: i32,
}

#[derive(Serialize, FromQueryResult)]
struct Offer {
    supplier_id: i64,
    supplier_name: String,
    book_id: Option<i64>,
    book_no: String,
    title: String,
    publisher: String,
    cost: Decimal,
    available: i32,
    updated_at: String,
}

async fn offers_for(state: &App, supplier_id: Option<i64>) -> Api<Vec<Offer>> {
    let (condition, values) =
        supplier_id.map_or(("", vec![]), |id| (" WHERE s.id=?", vec![id.into()]));
    Ok(Json(rows(&state.db, format!("SELECT o.supplier_id,s.name AS supplier_name,b.id AS book_id,o.book_no,o.title,o.publisher,
        o.cost,o.available,CAST(o.updated_at AS CHAR) AS updated_at FROM supplier_offers o JOIN suppliers s ON s.id=o.supplier_id
        LEFT JOIN books b ON b.book_no=o.book_no{condition} ORDER BY s.name,o.book_no"), values).await?))
}

async fn supplier_id(state: &App, headers: &HeaderMap) -> Result<i64, ApiError> {
    let user = auth::user(state, headers, "supplier").await?;
    Ok(row::<Id, _>(
        &state.db,
        "SELECT id FROM suppliers WHERE account_id=?",
        vec![user.id.into()],
    )
    .await?
    .ok_or(ApiError::missing("找不到供应商信息。"))?
    .id)
}

async fn staff_offers(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Offer>> {
    auth::user(&state, &headers, "staff").await?;
    offers_for(&state, None).await
}

async fn own_offers(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Offer>> {
    offers_for(&state, Some(supplier_id(&state, &headers).await?)).await
}

async fn publish(
    State(state): State<App>,
    headers: HeaderMap,
    Json(input): Json<OfferInput>,
) -> Api<Saved> {
    let id = supplier_id(&state, &headers).await?;
    if !(0..=100_000).contains(&input.available) {
        return Err(ApiError::invalid("可供数量须在 0–100000 册之间。"));
    }
    state.db.execute(stmt("INSERT INTO supplier_offers (supplier_id,book_no,title,publisher,cost,available) VALUES (?,?,?,?,?,?) AS incoming
        ON DUPLICATE KEY UPDATE title=incoming.title,publisher=incoming.publisher,cost=incoming.cost,available=incoming.available",
        vec![id.into(), book_number(&input.book_no)?.into(), field(&input.title, 120, true)?.into(),
             field(&input.publisher, 100, true)?.into(), money(&input.cost, Decimal::new(99_999_999, 2))?.into(), input.available.into()])).await?;
    Ok(Json(Saved { id }))
}

async fn remove_offer(
    State(state): State<App>,
    headers: HeaderMap,
    Path(book_no): Path<String>,
) -> Api<Saved> {
    let id = supplier_id(&state, &headers).await?;
    state
        .db
        .execute(stmt(
            "DELETE FROM supplier_offers WHERE supplier_id=? AND book_no=?",
            vec![id.into(), book_number(&book_no)?.into()],
        ))
        .await?;
    Ok(Json(Saved { id }))
}

#[derive(Serialize, FromQueryResult)]
struct Quote {
    id: i64,
    customer_name: String,
    query_text: String,
    note: String,
    reply: Option<String>,
    quoted_price: Option<Decimal>,
    created_at: String,
    replied_at: Option<String>,
}

async fn quotes_for(state: &App, customer_id: Option<i64>) -> Api<Vec<Quote>> {
    let (condition, values) = customer_id.map_or(("", vec![]), |id| {
        (" WHERE q.customer_id=?", vec![id.into()])
    });
    Ok(Json(rows(&state.db, format!("SELECT q.id,a.name AS customer_name,q.query_text,q.note,q.reply,q.quoted_price,
        CAST(q.created_at AS CHAR) AS created_at,CAST(q.replied_at AS CHAR) AS replied_at FROM quote_requests q
        JOIN accounts a ON a.id=q.customer_id{condition} ORDER BY q.id DESC"), values).await?))
}

async fn own_quotes(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Quote>> {
    quotes_for(
        &state,
        Some(auth::user(&state, &headers, "customer").await?.id),
    )
    .await
}

async fn staff_quotes(State(state): State<App>, headers: HeaderMap) -> Api<Vec<Quote>> {
    auth::user(&state, &headers, "staff").await?;
    quotes_for(&state, None).await
}

#[derive(Deserialize)]
struct Ask {
    query_text: String,
    note: String,
}

async fn ask(State(state): State<App>, headers: HeaderMap, Json(input): Json<Ask>) -> Api<Saved> {
    let user = auth::user(&state, &headers, "customer").await?;
    let id = state
        .db
        .execute(stmt(
            "INSERT INTO quote_requests (customer_id,query_text,note) VALUES (?,?,?)",
            vec![
                user.id.into(),
                field(&input.query_text, 160, true)?.into(),
                field(&input.note, 400, false)?.into(),
            ],
        ))
        .await?
        .last_insert_id() as i64;
    Ok(Json(Saved { id }))
}

#[derive(Deserialize)]
struct Reply {
    reply: String,
    quoted_price: Option<String>,
}

async fn reply(
    State(state): State<App>,
    headers: HeaderMap,
    Path(id): Path<i64>,
    Json(input): Json<Reply>,
) -> Api<Saved> {
    auth::user(&state, &headers, "staff").await?;
    let price = input
        .quoted_price
        .filter(|s| !s.trim().is_empty())
        .map(|price| money(&price, Decimal::new(99_999_999, 2)))
        .transpose()?;
    let result = state
        .db
        .execute(stmt(
            "UPDATE quote_requests SET reply=?,quoted_price=?,replied_at=NOW() WHERE id=?",
            vec![
                field(&input.reply, 400, true)?.into(),
                price.into(),
                id.into(),
            ],
        ))
        .await?;
    if result.rows_affected() == 0 {
        return Err(ApiError::missing("找不到该询价。"));
    }
    Ok(Json(Saved { id }))
}

pub fn routes() -> Router<App> {
    Router::new()
        .route("/staff/inventory", get(inventory))
        .route("/staff/inventory/{id}", get(movements).post(adjust_stock))
        .route("/staff/shortages", get(shortages).post(register_shortage))
        .route("/staff/purchases", get(purchases).post(purchase))
        .route("/staff/purchases/{id}/receive", post(receive))
        .route("/staff/customers", get(customers))
        .route("/staff/customers/{id}/deposit", post(deposit))
        .route("/staff/customers/{id}/credit", put(credit))
        .route("/staff/suppliers", get(suppliers).post(new_supplier))
        .route("/staff/suppliers/{id}", put(update_supplier))
        .route("/staff/offers", get(staff_offers))
        .route("/supplier/offers", get(own_offers).post(publish))
        .route(
            "/supplier/offers/{book_no}",
            axum::routing::delete(remove_offer),
        )
        .route("/quotes", get(own_quotes).post(ask))
        .route("/staff/quotes", get(staff_quotes))
        .route("/staff/quotes/{id}", put(reply))
}
