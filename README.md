# 纸间书店

数据库系统原理课程设计实验 15–17。顾客通过网页查书、下单和查看物流，员工在桌面工作台维护书目与库存、办理采购和发货，供应商在独立入口发布供货目录。

## 启动本机书店

本工作区连接现有的 `MySQL80` 服务，书店数据位于 `127.0.0.1:3306/paper_trail`。本机 `.env` 已配置专用数据库账号。在本目录的 PowerShell 运行以下命令。

```powershell
.\Start-Bookstore.ps1
```

启动脚本通过 Windows 服务管理器检查并按需启动 `MySQL80`，构建前端，再启动 Rust 服务。Windows 版后端校验数据库指向本机 3306。书店进程退出后，`MySQL80` 继续由 Windows 管理。

### 异步服务与故障切换

入口进程用 Tokio 运行 HTTP 网关，并管理两个只监听本机随机端口的 Rust 工作进程。这两个进程共享 `MySQL80` 中的书目、订单和登录会话。工作进程故障后会被移出流量，网关按退避间隔拉起替代进程。启动脚本也会在入口进程异常退出后自动重启它。按 Ctrl+C 结束应用。

| 检查地址 | 返回内容 |
| --- | --- |
| [存活检查](http://127.0.0.1:8420/health/live) | 网关是否响应，以及目前可用的工作进程数 |
| [就绪检查](http://127.0.0.1:8420/health/ready) | 至少一个工作进程可访问书店数据库时返回 200，否则返回 503 |

每个工作进程最多使用 8 个 MySQL 连接，并给连接获取设置了超时。网关限制并发请求数。读请求遇到工作进程故障时可切换到另一个工作进程。写入结果不明确时，界面提示先核对业务记录，订单可以用原请求编号重试。

这套部署覆盖同一台 Windows 上的工作进程故障。入口进程、Windows 主机及 `MySQL80` 是整个应用的公共依赖。数据库不可用时，书店页面仍可打开，业务接口会返回暂不可用。

| 入口 | 地址 | 演示账号 | 演示密码 |
| --- | --- | --- | --- |
| 顾客书架 | [打开书店](http://127.0.0.1:8420/) | `reader` | `ReadDemo246` |
| 员工工作台 | [打开工作台](http://127.0.0.1:8420/desk) | `desk` | `DeskDemo246` |
| 供应商 | [打开供货目录](http://127.0.0.1:8420/supplier) | `supply` | `SupplyDemo246` |

员工桌面端在服务启动后从另一终端运行。首次安装会下载 Electron 运行时。

```powershell
Set-Location desktop
npm ci
npx install-electron
npm start
```

应用通过 `BOOKSTORE_URL` 配置桌面端连接地址，默认指向本机的 Rust 服务。

## 在其他环境初始化书店

需要 MySQL 8.0.19+、rustup 和 Node.js 22.12+。项目的 [rust-toolchain.toml](rust-toolchain.toml) 使用 Rust stable 及配套的 rust-analyzer、rustfmt 和 Clippy。

1. 用具备建库权限的账号执行 [create-database.sql](database/create-database.sql)，为书店准备数据库及专用账号。
2. 将 [.env.example](.env.example) 复制为 `.env`，配置 `BOOKSTORE_DB`。连接串中的特殊字符按 URL 规则进行百分号编码。
3. 在新建的空库执行以下命令初始化演示数据、构建前端并启动服务。连接已有书店数据时直接运行启动命令。

```powershell
npm --prefix frontend ci
npm --prefix frontend run build
cargo run --locked --manifest-path backend/Cargo.toml -- --init --demo
cargo run --locked --manifest-path backend/Cargo.toml
```

初始化需要建表、建视图、创建触发器和存储过程的权限。正式运行可另配只有查询、数据写入和例程执行权限的账号。对外部署时省略 `--demo`，初始化前用 `BOOKSTORE_STAFF_USER` 与 `BOOKSTORE_STAFF_PASSWORD` 设置首个员工账号，配置 HTTPS 反向代理及 `BOOKSTORE_SECURE_COOKIE=1`。

## 实验材料

- [实验设计与验收](实验设计与验收.md)
- [MySQL 表、视图、触发器和存储过程](database/schema.sql)
- [数据库访问和角色权限](backend/src/auth.rs)
- [订单和发货接口](backend/src/orders.rs)
