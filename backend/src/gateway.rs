use std::{
    error::Error,
    net::{Ipv4Addr, SocketAddr},
    path::{Path, PathBuf},
    process::Stdio,
    sync::{
        atomic::{AtomicUsize, Ordering},
        Arc,
    },
    time::{Duration, Instant},
};

use axum::{
    body::Body,
    extract::{Request, State},
    http::{header, HeaderMap, HeaderName, HeaderValue, Method, StatusCode, Uri},
    response::{IntoResponse, Response},
    routing::{any, get},
    Json, Router,
};
use hyper::body::Body as _;
use hyper_util::{
    client::legacy::{connect::HttpConnector, Client},
    rt::TokioExecutor,
};
use serde::Serialize;
use tokio::{
    io::{AsyncBufReadExt, BufReader},
    net::TcpListener,
    process::Command,
    sync::{watch, Semaphore},
    task::JoinSet,
    time::{interval, sleep, timeout, MissedTickBehavior},
};
use tower_http::services::{ServeDir, ServeFile};

use crate::ApiError;

const WORKER_COUNT: usize = 2;
const MAX_ACTIVE_API_REQUESTS: usize = 48;
type HttpClient = Client<HttpConnector, Body>;
type WorkerAddress = watch::Receiver<Option<SocketAddr>>;
type WorkerError = Box<dyn Error + Send + Sync>;

#[derive(Clone)]
struct Gateway {
    client: HttpClient,
    workers: Arc<[WorkerAddress]>,
    next: Arc<AtomicUsize>,
    permits: Arc<Semaphore>,
}

fn http_client() -> HttpClient {
    let mut connector = HttpConnector::new();
    connector.set_connect_timeout(Some(Duration::from_millis(400)));
    Client::builder(TokioExecutor::new())
        .retry_canceled_requests(false)
        .pool_max_idle_per_host(8)
        .build(connector)
}

pub async fn serve(bind: SocketAddr, dist: PathBuf) -> Result<(), Box<dyn Error>> {
    let listener = TcpListener::bind(bind).await?;
    let executable = std::env::current_exe()?;
    let client = http_client();
    let mut supervisors = JoinSet::new();
    let mut workers = Vec::with_capacity(WORKER_COUNT);
    for slot in 0..WORKER_COUNT {
        let (ready, address) = watch::channel(None);
        workers.push(address);
        supervisors.spawn(supervise(executable.clone(), slot, ready, client.clone()));
    }
    let gateway = Gateway {
        client,
        workers: workers.into(),
        next: Arc::new(AtomicUsize::new(0)),
        permits: Arc::new(Semaphore::new(MAX_ACTIVE_API_REQUESTS)),
    };
    let router = Router::new()
        .route("/health/live", get(live))
        .route("/health/ready", get(ready))
        .route("/api", any(forward))
        .route("/api/{*path}", any(forward))
        .fallback_service(ServeDir::new(&dist).fallback(ServeFile::new(dist.join("index.html"))))
        .with_state(gateway);
    println!("纸间书店 http://{bind}");
    let result = axum::serve(listener, router)
        .with_graceful_shutdown(shutdown_signal())
        .await;
    supervisors.shutdown().await;
    result?;
    Ok(())
}

async fn shutdown_signal() {
    #[cfg(unix)]
    {
        use tokio::signal::unix::{signal, SignalKind};
        if let Ok(mut terminate) = signal(SignalKind::terminate()) {
            tokio::select! {
                _ = tokio::signal::ctrl_c() => {}
                _ = terminate.recv() => {}
            }
            return;
        }
    }
    let _ = tokio::signal::ctrl_c().await;
}

async fn supervise(
    exe: PathBuf,
    slot: usize,
    ready: watch::Sender<Option<SocketAddr>>,
    client: HttpClient,
) {
    let mut delay = Duration::from_millis(350);
    loop {
        let started = Instant::now();
        if let Err(error) = run_worker(&exe, slot, &ready, &client).await {
            eprintln!("书店工作进程 {slot} 已退出：{error}");
        }
        ready.send_if_modified(|address| address.take().is_some());
        if started.elapsed() >= Duration::from_secs(10) {
            delay = Duration::from_millis(350);
        }
        sleep(delay).await;
        delay = (delay * 2).min(Duration::from_secs(5));
    }
}

async fn run_worker(
    exe: &Path,
    slot: usize,
    ready: &watch::Sender<Option<SocketAddr>>,
    client: &HttpClient,
) -> Result<(), WorkerError> {
    let mut command = Command::new(exe);
    command
        .arg("--worker")
        .arg(slot.to_string())
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .kill_on_drop(true);
    #[cfg(windows)]
    command.creation_flags(0x08000000);
    let mut child = command.spawn()?;
    let _parent_pipe = child.stdin.take().ok_or("工作进程控制管道不可用")?;
    let stdout = child.stdout.take().ok_or("无法读取工作进程的监听端口")?;
    let mut output = BufReader::new(stdout);
    let mut port = String::new();
    timeout(Duration::from_secs(5), output.read_line(&mut port)).await??;
    let address = SocketAddr::from((Ipv4Addr::LOCALHOST, port.trim().parse::<u16>()?));
    let probe: Uri = format!("http://{address}/internal/ready").parse()?;
    eprintln!(
        "书店工作进程 {slot} 已启动，PID {}",
        child.id().unwrap_or_default()
    );
    let mut ticker = interval(Duration::from_millis(700));
    ticker.set_missed_tick_behavior(MissedTickBehavior::Skip);
    loop {
        tokio::select! {
            status = child.wait() => return Err(format!("退出状态 {}", status?).into()),
            _ = ticker.tick() => {
                let available = matches!(
                    timeout(Duration::from_millis(1100), client.get(probe.clone())).await,
                    Ok(Ok(response)) if response.status() == StatusCode::NO_CONTENT
                );
                let value = available.then_some(address);
                ready.send_if_modified(|current| {
                    if *current == value { return false; }
                    *current = value;
                    true
                });
            }
        }
    }
}

#[derive(Serialize)]
struct Health {
    status: &'static str,
    ready_workers: usize,
    total_workers: usize,
}

fn health(state: &Gateway, readiness: bool) -> Response {
    let active = state
        .workers
        .iter()
        .filter(|worker| worker.borrow().is_some())
        .count();
    let status = if active == 0 && readiness {
        StatusCode::SERVICE_UNAVAILABLE
    } else {
        StatusCode::OK
    };
    (
        status,
        [(header::CACHE_CONTROL, HeaderValue::from_static("no-store"))],
        Json(Health {
            status: if readiness && active == 0 {
                "unavailable"
            } else if active < WORKER_COUNT {
                "degraded"
            } else {
                "healthy"
            },
            ready_workers: active,
            total_workers: WORKER_COUNT,
        }),
    )
        .into_response()
}

async fn live(State(state): State<Gateway>) -> Response {
    health(&state, false)
}
async fn ready(State(state): State<Gateway>) -> Response {
    health(&state, true)
}

fn strip_hop_headers(headers: &mut HeaderMap) {
    let connection_options: Vec<HeaderName> = headers
        .get_all(header::CONNECTION)
        .iter()
        .filter_map(|value| value.to_str().ok())
        .flat_map(|value| value.split(','))
        .filter_map(|name| HeaderName::from_bytes(name.trim().as_bytes()).ok())
        .collect();
    for name in connection_options {
        headers.remove(name);
    }
    for name in [
        "connection",
        "proxy-connection",
        "keep-alive",
        "te",
        "trailer",
        "transfer-encoding",
        "upgrade",
        "proxy-authenticate",
        "proxy-authorization",
    ] {
        headers.remove(name);
    }
}

async fn forward(State(state): State<Gateway>, request: Request) -> Response {
    let Ok(_permit) = state.permits.try_acquire() else {
        return ApiError::unavailable().into_response();
    };
    let (parts, body) = request.into_parts();
    let replayable = matches!(parts.method, Method::GET | Method::HEAD) && body.is_end_stream();
    let mut body = Some(body);
    let path = parts.uri.path_and_query().map_or("/", |path| path.as_str());
    let mut headers = parts.headers;
    strip_hop_headers(&mut headers);
    headers.remove(header::HOST);
    let start = state.next.fetch_add(1, Ordering::Relaxed) % state.workers.len();
    let addresses: Vec<_> = state
        .workers
        .iter()
        .cycle()
        .skip(start)
        .take(state.workers.len())
        .filter_map(|worker| *worker.borrow())
        .collect();
    for (index, address) in addresses.iter().enumerate() {
        let uri = match format!("http://{address}{path}").parse::<Uri>() {
            Ok(uri) => uri,
            Err(_) => return ApiError::invalid("请求路径无效。").into_response(),
        };
        let mut upstream = Request::new(body.take().unwrap_or_else(Body::empty));
        *upstream.method_mut() = parts.method.clone();
        *upstream.uri_mut() = uri;
        *upstream.headers_mut() = headers.clone();
        let response = state.client.request(upstream);
        let received = if replayable {
            timeout(Duration::from_secs(8), response)
                .await
                .ok()
                .and_then(Result::ok)
        } else {
            response.await.ok()
        };
        if let Some(received) = received {
            if !replayable
                || received.status() != StatusCode::SERVICE_UNAVAILABLE
                || index + 1 == addresses.len()
            {
                let (mut parts, body) = received.into_parts();
                strip_hop_headers(&mut parts.headers);
                return Response::from_parts(parts, Body::new(body));
            }
        }
        if !replayable {
            return ApiError(
                StatusCode::SERVICE_UNAVAILABLE,
                "暂未收到操作结果，请先核对记录，再决定是否重试。",
            )
            .into_response();
        }
    }
    ApiError::unavailable().into_response()
}
