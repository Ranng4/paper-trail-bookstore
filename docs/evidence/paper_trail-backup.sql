SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS=0;
DROP TABLE IF EXISTS `accounts`;
CREATE TABLE `accounts` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `username` varchar(32) NOT NULL,
  `password_hash` varchar(255) NOT NULL,
  `role` varchar(12) NOT NULL,
  `name` varchar(100) NOT NULL,
  `address` varchar(240) NOT NULL DEFAULT '',
  `balance` decimal(12,2) NOT NULL DEFAULT '0.00',
  `credit_level` tinyint unsigned NOT NULL DEFAULT '1',
  `credit_limit` decimal(12,2) NOT NULL DEFAULT '0.00',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `username` (`username`),
  CONSTRAINT `accounts_chk_1` CHECK ((`role` in (_utf8mb4'customer',_utf8mb4'staff',_utf8mb4'supplier'))),
  CONSTRAINT `accounts_chk_2` CHECK ((`credit_level` between 1 and 5)),
  CONSTRAINT `accounts_chk_3` CHECK ((`credit_limit` >= 0)),
  CONSTRAINT `accounts_chk_4` CHECK (((`role` = _utf8mb4'customer') or ((`balance` = 0) and (`credit_level` = 1) and (`credit_limit` = 0)))),
  CONSTRAINT `accounts_chk_5` CHECK (((`credit_level` in (3,4)) or (`credit_limit` = 0))),
  CONSTRAINT `accounts_chk_6` CHECK (((`credit_level` = 5) or (`balance` >= -(`credit_limit`))))
) ENGINE=InnoDB AUTO_INCREMENT=6 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `accounts` (`id`, `username`, `password_hash`, `role`, `name`, `address`, `balance`, `credit_level`, `credit_limit`, `created_at`) VALUES (1, 'desk', '$argon2id$v=19$m=19456,t=2,p=1$EWcJSdprGUKtq3+CYF4Ddg$mo2nLmag71jorI6C4cbVixvnsCXmPcHvgjd7fro7t/s', 'staff', '书店管理员', '', '0.00', 1, '0.00', '2026-12-11 08:15:50');
INSERT INTO `accounts` (`id`, `username`, `password_hash`, `role`, `name`, `address`, `balance`, `credit_level`, `credit_limit`, `created_at`) VALUES (2, 'reader', '$argon2id$v=19$m=19456,t=2,p=1$aW5dCd4wkfvmviTUgFsyNw$3v+xM8i1hPR5b+KRCqKL8FdHSsYranXim2YI1D3cwCM', 'customer', '林书宁', '武汉市洪山区珞喻路 1037 号', '56.05', 3, '120.00', '2026-12-11 08:15:50');
INSERT INTO `accounts` (`id`, `username`, `password_hash`, `role`, `name`, `address`, `balance`, `credit_level`, `credit_limit`, `created_at`) VALUES (3, 'reader2', '$argon2id$v=19$m=19456,t=2,p=1$ca33Suui/MoRTG4sXxmphg$90D1mMr5+0Oh5b9H61TVRNT5II4PPXOqKqp/OUMohdU', 'customer', '周砚青', '武汉市武昌区昙华林 18 号', '85.00', 1, '0.00', '2026-12-11 08:15:50');
INSERT INTO `accounts` (`id`, `username`, `password_hash`, `role`, `name`, `address`, `balance`, `credit_level`, `credit_limit`, `created_at`) VALUES (4, 'supply', '$argon2id$v=19$m=19456,t=2,p=1$5nDAOwt3d5Wo/ObgnscuIQ$YK8orsdGvYJal9NeC9ZgwWAMR8LOVpLe9Kbyz2fshis', 'supplier', '青岚出版发行', '', '0.00', 1, '0.00', '2026-12-11 08:15:50');
INSERT INTO `accounts` (`id`, `username`, `password_hash`, `role`, `name`, `address`, `balance`, `credit_level`, `credit_limit`, `created_at`) VALUES (5, 'supply2', '$argon2id$v=19$m=19456,t=2,p=1$0g5YMH/GnR2Bo+t2X1wFnQ$4VdSRd0FuivxzJN9ej39s+fY2fcSmG5ZeCeGAtN+gFs', 'supplier', '未名图书发行社', '', '0.00', 1, '0.00', '2026-12-11 08:15:50');

DROP TABLE IF EXISTS `balance_entries`;
CREATE TABLE `balance_entries` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `account_id` bigint NOT NULL,
  `order_id` bigint DEFAULT NULL,
  `amount` decimal(12,2) NOT NULL,
  `balance_after` decimal(12,2) NOT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `order_id` (`order_id`),
  KEY `account_id` (`account_id`),
  CONSTRAINT `balance_entries_ibfk_1` FOREIGN KEY (`account_id`) REFERENCES `accounts` (`id`),
  CONSTRAINT `balance_entries_ibfk_2` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `balance_entries_chk_1` CHECK ((`amount` <> 0)),
  CONSTRAINT `balance_entries_chk_2` CHECK ((((`order_id` is null) and (`amount` > 0)) or ((`order_id` is not null) and (`amount` < 0))))
) ENGINE=InnoDB AUTO_INCREMENT=6 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `balance_entries` (`id`, `account_id`, `order_id`, `amount`, `balance_after`, `created_at`) VALUES (1, 2, NULL, '300.00', '300.00', '2026-12-11 08:15:50');
INSERT INTO `balance_entries` (`id`, `account_id`, `order_id`, `amount`, `balance_after`, `created_at`) VALUES (2, 3, NULL, '85.00', '85.00', '2026-12-11 08:15:50');
INSERT INTO `balance_entries` (`id`, `account_id`, `order_id`, `amount`, `balance_after`, `created_at`) VALUES (4, 2, 3, '-135.15', '164.85', '2026-12-11 08:17:23');
INSERT INTO `balance_entries` (`id`, `account_id`, `order_id`, `amount`, `balance_after`, `created_at`) VALUES (5, 2, 1, '-108.80', '56.05', '2026-12-11 08:19:14');

DROP TABLE IF EXISTS `book_authors`;
CREATE TABLE `book_authors` (
  `book_id` bigint NOT NULL,
  `position` tinyint unsigned NOT NULL,
  `name` varchar(80) NOT NULL,
  PRIMARY KEY (`book_id`,`position`),
  UNIQUE KEY `book_id` (`book_id`,`name`),
  CONSTRAINT `book_authors_ibfk_1` FOREIGN KEY (`book_id`) REFERENCES `books` (`id`) ON DELETE CASCADE,
  CONSTRAINT `book_authors_chk_1` CHECK ((`position` between 1 and 4))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (1, 2, '杜小勇');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (1, 1, '王珊');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (1, 3, '陈红');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (2, 2, 'Jeremy Tinley');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (2, 1, 'Silvia Botros');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (3, 2, 'David R. O\'Hallaron');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (3, 1, 'Randal E. Bryant');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (4, 1, 'James F. Kurose');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (4, 2, 'Keith W. Ross');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (5, 2, 'Charles E. Leiserson');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (5, 4, 'Clifford Stein');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (5, 3, 'Ronald L. Rivest');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (5, 1, 'Thomas H. Cormen');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (6, 2, 'Gerald Jay Sussman');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (6, 1, 'Harold Abelson');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (7, 1, 'Abraham Silberschatz');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (7, 2, 'Henry F. Korth');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (7, 3, 'S. Sudarshan');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (8, 1, 'Andrew S. Tanenbaum');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (8, 2, 'Herbert Bos');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (9, 1, 'Alfred V. Aho');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (9, 2, 'Monica S. Lam');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (9, 3, 'Ravi Sethi');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (10, 1, 'Martin Fowler');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (11, 1, 'Steve McConnell');
INSERT INTO `book_authors` (`book_id`, `position`, `name`) VALUES (12, 1, 'Martin Kleppmann');

DROP TABLE IF EXISTS `book_keywords`;
CREATE TABLE `book_keywords` (
  `book_id` bigint NOT NULL,
  `position` tinyint unsigned NOT NULL,
  `keyword` varchar(40) NOT NULL,
  PRIMARY KEY (`book_id`,`position`),
  UNIQUE KEY `book_id` (`book_id`,`keyword`),
  CONSTRAINT `book_keywords_ibfk_1` FOREIGN KEY (`book_id`) REFERENCES `books` (`id`) ON DELETE CASCADE,
  CONSTRAINT `book_keywords_chk_1` CHECK ((`position` between 1 and 10))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (1, 2, 'SQL');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (1, 1, '关系数据库');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (2, 1, 'InnoDB');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (2, 2, '索引');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (3, 1, '汇编');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (3, 2, '虚拟内存');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (4, 1, 'TCP/IP');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (4, 2, '拥塞控制');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (5, 1, '算法分析');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (6, 1, 'Scheme');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (7, 1, '事务');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (7, 2, '范式');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (8, 2, '内存管理');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (8, 1, '进程');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (9, 2, '编译优化');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (9, 1, '语法分析');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (10, 2, '代码坏味道');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (10, 1, '重构');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (11, 1, '软件构建');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (11, 2, '防御式编程');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (12, 1, '分布式系统');
INSERT INTO `book_keywords` (`book_id`, `position`, `keyword`) VALUES (12, 2, '复制');

DROP TABLE IF EXISTS `book_volumes`;
CREATE TABLE `book_volumes` (
  `book_id` bigint NOT NULL,
  `volume_no` smallint unsigned NOT NULL,
  `title` varchar(120) NOT NULL,
  PRIMARY KEY (`book_id`,`volume_no`),
  CONSTRAINT `book_volumes_ibfk_1` FOREIGN KEY (`book_id`) REFERENCES `books` (`id`) ON DELETE CASCADE,
  CONSTRAINT `book_volumes_chk_1` CHECK ((`volume_no` > 0))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `book_volumes` (`book_id`, `volume_no`, `title`) VALUES (1, 1, '基础篇');
INSERT INTO `book_volumes` (`book_id`, `volume_no`, `title`) VALUES (1, 2, '进阶篇');

DROP TABLE IF EXISTS `books`;
CREATE TABLE `books` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `book_no` varchar(32) NOT NULL,
  `title` varchar(120) NOT NULL,
  `publisher` varchar(100) NOT NULL,
  `category` varchar(40) NOT NULL,
  `price` decimal(8,2) NOT NULL,
  `summary` varchar(800) NOT NULL DEFAULT '',
  `contents` text,
  `cover_style` varchar(16) NOT NULL DEFAULT 'ink',
  `stock` int NOT NULL DEFAULT '0',
  `min_stock` int NOT NULL DEFAULT '0',
  `shelf` varchar(40) NOT NULL DEFAULT '',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `book_no` (`book_no`),
  KEY `category` (`category`,`id`),
  CONSTRAINT `books_chk_1` CHECK ((`price` > 0)),
  CONSTRAINT `books_chk_2` CHECK ((`stock` >= 0)),
  CONSTRAINT `books_chk_3` CHECK ((`min_stock` between 0 and 100000)),
  CONSTRAINT `books_chk_4` CHECK ((`cover_style` in (_utf8mb4'ink',_utf8mb4'fern',_utf8mb4'ochre',_utf8mb4'brick',_utf8mb4'plum',_utf8mb4'blue',_utf8mb4'sand',_utf8mb4'slate')))
) ENGINE=InnoDB AUTO_INCREMENT=13 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (1, '9787040591255', '数据库系统概论（第6版）', '高等教育出版社', '数据库', '59.00', '王珊、杜小勇、陈红编著。以关系数据库为主线，系统讲述数据模型、SQL、完整性、安全、查询优化、恢复与并发控制。', '第1章 绪论\n第2章 关系数据库\n第3章 SQL\n第4章 数据库安全性\n第5章 数据库完整性\n第6章 关系数据理论', 'ink', 25, 6, 'A-01', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (2, '9787121442575', '高性能MySQL（第4版）', '电子工业出版社', '数据库', '100.00', 'Silvia Botros、Jeremy Tinley 著。围绕 MySQL 8.0 与 InnoDB 讲解模式设计、索引、查询优化、复制、高可用与云上运维。', '1 MySQL架构\n2 可靠性工程\n3 性能剖析\n4 模式设计\n5 索引\n6 查询优化', 'brick', 7, 4, 'A-02', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (3, '9787111544937', '深入理解计算机系统（原书第3版）', '机械工业出版社', '系统', '139.00', 'Randal E. Bryant、David R. O\'Hallaron 著。从程序员视角贯通数据表示、汇编、链接、虚拟内存、并发与网络编程。', '1 计算机系统漫游\n3 程序的机器级表示\n6 存储器层次结构\n9 虚拟内存\n12 并发编程', 'blue', 12, 5, 'B-01', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (4, '9787111696100', '计算机网络：自顶向下方法（原书第8版）', '机械工业出版社', '网络', '129.00', 'James F. Kurose、Keith W. Ross 著。从应用层出发层层向下，结合大量实验讲解协议与网络设计取舍。', '1 计算机网络与因特网\n2 应用层\n3 运输层\n4 网络层\n5 链路层', 'slate', 10, 4, 'C-01', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (5, '9787111407010', '算法导论（原书第3版）', '机械工业出版社', '算法', '128.00', 'Thomas H. Cormen 等四人合著。以严谨的证明覆盖排序、图算法、动态规划、线性规划与 NP 完全性。', '第2章 算法基础\n第4章 分治策略\n第15章 动态规划\n第22章 基本的图算法\n第34章 NP完全性', 'ochre', 8, 4, 'D-01', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (6, '9787111636663', '计算机程序的构造和解释（原书第2版）', '机械工业出版社', '编程', '79.00', 'Harold Abelson、Gerald Jay Sussman 著。以 Scheme 为语言讨论抽象、模块化、状态与环境模型、元语言抽象。', '1 构造过程抽象\n2 构造数据抽象\n3 模块化、对象和状态\n4 元语言抽象', 'fern', 7, 3, 'D-02', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (7, '9787111555667', '数据库系统概念（原书第7版）', '机械工业出版社', '数据库', '139.00', 'Abraham Silberschatz、Henry F. Korth、S. Sudarshan 著。覆盖关系模型、SQL、范式、存储与索引、事务与并行数据库。', '1 引言\n3 SQL\n7 关系数据库设计\n11 存储与文件结构\n17 事务', 'ink', 8, 5, 'A-03', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (8, '9787111573265', '现代操作系统（原书第4版）', '机械工业出版社', '系统', '89.00', 'Andrew S. Tanenbaum、Herbert Bos 著。讲述进程与线程、内存管理、文件系统、输入输出与虚拟化。', '1 引论\n2 进程与线程\n3 内存管理\n4 文件系统\n7 虚拟化', 'plum', 11, 4, 'B-02', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (9, '9787111258988', '编译原理（原书第2版）', '机械工业出版社', '编译', '89.00', 'Alfred V. Aho 等四人合著。龙书经典，从词法分析到代码生成，附大量语法分析算法与优化技术。', '1 引论\n3 词法分析\n4 语法分析\n6 中间代码生成\n8 代码生成', 'sand', 6, 3, 'D-03', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (10, '9787115508942', '重构：改善既有代码的设计（第2版）', '人民邮电出版社', '软件工程', '118.00', 'Martin Fowler 著。以具体代码坏味道驱动，给出可逐步执行的重构手法与测试保障方式。', '1 重构，第一个案例\n3 代码的坏味道\n6 重构手法\n12 大型重构', 'ochre', 14, 4, 'E-01', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (11, '9787121362293', '代码大全（第2版）', '电子工业出版社', '软件工程', '128.00', 'Steve McConnell 著。软件构建全书，覆盖变量命名、控制结构、防御式编程、调试与集成。', '第7章 高质量的子程序\n第8章 防御式编程\n第10章 使用变量的一般事项\n第23章 调试', 'brick', 5, 3, 'E-02', '2026-12-11 08:15:50');
INSERT INTO `books` (`id`, `book_no`, `title`, `publisher`, `category`, `price`, `summary`, `contents`, `cover_style`, `stock`, `min_stock`, `shelf`, `created_at`) VALUES (12, '9787519821968', '设计数据密集型应用', '中国电力出版社', '分布式', '128.00', 'Martin Kleppmann 著。讨论可靠性、可扩展性与可维护性，深入复制、分区、事务、一致性与流处理。', '1 可靠性、可扩展性与可维护性\n5 复制\n6 分区\n7 事务\n11 流处理', 'plum', 4, 3, 'E-03', '2026-12-11 08:15:50');

DROP TABLE IF EXISTS `inventory_movements`;
CREATE TABLE `inventory_movements` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `book_id` bigint NOT NULL,
  `quantity_delta` int NOT NULL,
  `stock_after` int NOT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `book_id` (`book_id`,`id`),
  CONSTRAINT `inventory_movements_ibfk_1` FOREIGN KEY (`book_id`) REFERENCES `books` (`id`),
  CONSTRAINT `inventory_movements_chk_1` CHECK ((`quantity_delta` <> 0)),
  CONSTRAINT `inventory_movements_chk_2` CHECK ((`stock_after` >= 0))
) ENGINE=InnoDB AUTO_INCREMENT=16 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (1, 1, 26, 26, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (2, 2, 8, 8, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (3, 3, 12, 12, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (4, 4, 10, 10, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (5, 5, 9, 9, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (6, 6, 7, 7, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (7, 8, 11, 11, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (8, 9, 6, 6, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (9, 10, 14, 14, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (10, 11, 5, 5, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (11, 12, 4, 4, '2026-12-11 08:15:50');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (12, 1, -1, 25, '2026-12-11 08:17:23');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (13, 2, -1, 7, '2026-12-11 08:17:23');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (14, 7, 8, 8, '2026-12-11 08:17:54');
INSERT INTO `inventory_movements` (`id`, `book_id`, `quantity_delta`, `stock_after`, `created_at`) VALUES (15, 5, -1, 8, '2026-12-11 08:19:14');

DROP TABLE IF EXISTS `manual_shortages`;
CREATE TABLE `manual_shortages` (
  `book_id` bigint NOT NULL,
  `supplier_id` bigint DEFAULT NULL,
  `quantity` int NOT NULL,
  `registered_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`book_id`),
  KEY `supplier_id` (`supplier_id`),
  CONSTRAINT `manual_shortages_ibfk_1` FOREIGN KEY (`book_id`) REFERENCES `books` (`id`),
  CONSTRAINT `manual_shortages_ibfk_2` FOREIGN KEY (`supplier_id`) REFERENCES `suppliers` (`id`),
  CONSTRAINT `manual_shortages_chk_1` CHECK ((`quantity` between 1 and 100000))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

DROP TABLE IF EXISTS `order_lines`;
CREATE TABLE `order_lines` (
  `order_id` bigint NOT NULL,
  `book_id` bigint NOT NULL,
  `book_title` varchar(120) NOT NULL,
  `quantity` int NOT NULL,
  `unit_price` decimal(8,2) NOT NULL,
  PRIMARY KEY (`order_id`,`book_id`),
  KEY `book_id` (`book_id`,`order_id`),
  CONSTRAINT `order_lines_ibfk_1` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`),
  CONSTRAINT `order_lines_ibfk_2` FOREIGN KEY (`book_id`) REFERENCES `books` (`id`),
  CONSTRAINT `order_lines_chk_1` CHECK ((`quantity` between 1 and 999)),
  CONSTRAINT `order_lines_chk_2` CHECK ((`unit_price` > 0))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `order_lines` (`order_id`, `book_id`, `book_title`, `quantity`, `unit_price`) VALUES (1, 5, '算法导论（原书第3版）', 1, '128.00');
INSERT INTO `order_lines` (`order_id`, `book_id`, `book_title`, `quantity`, `unit_price`) VALUES (2, 1, '数据库系统概论（第6版）', 2, '59.00');
INSERT INTO `order_lines` (`order_id`, `book_id`, `book_title`, `quantity`, `unit_price`) VALUES (3, 1, '数据库系统概论（第6版）', 1, '59.00');
INSERT INTO `order_lines` (`order_id`, `book_id`, `book_title`, `quantity`, `unit_price`) VALUES (3, 2, '高性能MySQL（第4版）', 1, '100.00');
INSERT INTO `order_lines` (`order_id`, `book_id`, `book_title`, `quantity`, `unit_price`) VALUES (4, 4, '计算机网络：自顶向下方法（原书第8版）', 1, '129.00');

DROP TABLE IF EXISTS `orders`;
CREATE TABLE `orders` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `customer_id` bigint NOT NULL,
  `request_id` char(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  `address` varchar(240) NOT NULL,
  `discount_percent` tinyint unsigned NOT NULL,
  `subtotal` decimal(12,2) NOT NULL DEFAULT '0.00',
  `total` decimal(12,2) NOT NULL DEFAULT '0.00',
  `status` varchar(12) NOT NULL DEFAULT 'pending',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `customer_id_2` (`customer_id`,`request_id`),
  KEY `customer_id` (`customer_id`,`id`),
  KEY `status` (`status`,`id`),
  CONSTRAINT `orders_ibfk_1` FOREIGN KEY (`customer_id`) REFERENCES `accounts` (`id`),
  CONSTRAINT `orders_chk_1` CHECK ((`discount_percent` in (10,15,20,25))),
  CONSTRAINT `orders_chk_2` CHECK ((`subtotal` >= 0)),
  CONSTRAINT `orders_chk_3` CHECK ((`status` in (_utf8mb4'pending',_utf8mb4'shipped'))),
  CONSTRAINT `orders_chk_4` CHECK (((`total` >= 0) and (`total` <= `subtotal`)))
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `orders` (`id`, `customer_id`, `request_id`, `address`, `discount_percent`, `subtotal`, `total`, `status`, `created_at`) VALUES (1, 2, 'cb6370a5-ef67-45af-a597-cb248ac25001', '武汉市洪山区珞喻路 1037 号', 15, '128.00', '108.80', 'shipped', '2026-12-09 08:15:50');
INSERT INTO `orders` (`id`, `customer_id`, `request_id`, `address`, `discount_percent`, `subtotal`, `total`, `status`, `created_at`) VALUES (2, 3, 'cb6370a5-ef67-45af-a597-cb248ac25002', '武汉市武昌区昙华林 18 号', 10, '118.00', '106.20', 'pending', '2026-12-10 08:15:50');
INSERT INTO `orders` (`id`, `customer_id`, `request_id`, `address`, `discount_percent`, `subtotal`, `total`, `status`, `created_at`) VALUES (3, 2, '6f8eaf16-6ea2-4e63-924f-68064e6b368b', '武汉市洪山区珞喻路 1037 号', 15, '159.00', '135.15', 'shipped', '2026-12-11 08:16:46');
INSERT INTO `orders` (`id`, `customer_id`, `request_id`, `address`, `discount_percent`, `subtotal`, `total`, `status`, `created_at`) VALUES (4, 2, 'cb6370a5-ef67-45af-a597-cb248ac25099', '武汉市洪山区珞喻路 1037 号', 15, '129.00', '109.65', 'pending', '2026-12-11 08:19:10');

DROP TABLE IF EXISTS `purchase_orders`;
CREATE TABLE `purchase_orders` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `book_id` bigint NOT NULL,
  `supplier_id` bigint NOT NULL,
  `quantity` int NOT NULL,
  `unit_cost` decimal(8,2) NOT NULL,
  `status` varchar(12) NOT NULL DEFAULT 'ordered',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `received_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `book_id` (`book_id`,`status`),
  KEY `supplier_id` (`supplier_id`),
  CONSTRAINT `purchase_orders_ibfk_1` FOREIGN KEY (`book_id`) REFERENCES `books` (`id`),
  CONSTRAINT `purchase_orders_ibfk_2` FOREIGN KEY (`supplier_id`) REFERENCES `suppliers` (`id`),
  CONSTRAINT `purchase_orders_chk_1` CHECK ((`quantity` between 1 and 100000)),
  CONSTRAINT `purchase_orders_chk_2` CHECK ((`unit_cost` > 0)),
  CONSTRAINT `purchase_orders_chk_3` CHECK ((`status` in (_utf8mb4'ordered',_utf8mb4'received'))),
  CONSTRAINT `purchase_orders_chk_4` CHECK (((`status` = _utf8mb4'received') = (`received_at` is not null)))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `purchase_orders` (`id`, `book_id`, `supplier_id`, `quantity`, `unit_cost`, `status`, `created_at`, `received_at`) VALUES (1, 7, 1, 8, '83.40', 'received', '2026-12-11 08:17:48', '2026-12-11 08:17:54');

DROP TABLE IF EXISTS `quote_requests`;
CREATE TABLE `quote_requests` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `customer_id` bigint NOT NULL,
  `query_text` varchar(160) NOT NULL,
  `note` varchar(400) NOT NULL DEFAULT '',
  `reply` varchar(400) DEFAULT NULL,
  `quoted_price` decimal(8,2) DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `replied_at` datetime DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `customer_id` (`customer_id`),
  CONSTRAINT `quote_requests_ibfk_1` FOREIGN KEY (`customer_id`) REFERENCES `accounts` (`id`),
  CONSTRAINT `quote_requests_chk_1` CHECK ((`quoted_price` > 0)),
  CONSTRAINT `quote_requests_chk_2` CHECK (((`reply` is null) = (`replied_at` is null)))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `quote_requests` (`id`, `customer_id`, `query_text`, `note`, `reply`, `quoted_price`, `created_at`, `replied_at`) VALUES (1, 2, '《数据库系统实现》', '想确认是否有杨冬青译本的在售渠道。', NULL, NULL, '2026-12-11 08:15:50', NULL);

DROP TABLE IF EXISTS `sessions`;
CREATE TABLE `sessions` (
  `token_hash` char(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  `account_id` bigint NOT NULL,
  `expires_at` datetime NOT NULL,
  PRIMARY KEY (`token_hash`),
  KEY `expires_at` (`expires_at`),
  KEY `account_id` (`account_id`),
  CONSTRAINT `sessions_ibfk_1` FOREIGN KEY (`account_id`) REFERENCES `accounts` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `sessions` (`token_hash`, `account_id`, `expires_at`) VALUES ('1a848170f6018137928d0e7b387186ef5c55c065acb9e04548e6563de033ae5a', 1, '2026-12-11 20:19:09');
INSERT INTO `sessions` (`token_hash`, `account_id`, `expires_at`) VALUES ('b462049abf8a6405782dbf7f7cd474a5115b89a76e43173a8d809d9adf38a915', 2, '2026-12-11 20:19:10');
INSERT INTO `sessions` (`token_hash`, `account_id`, `expires_at`) VALUES ('cb643a884f9d98f66aa9d2da67eb9bb7198aa09a175cb5e514c226bc59625de3', 4, '2026-12-11 20:18:28');

DROP TABLE IF EXISTS `shipments`;
CREATE TABLE `shipments` (
  `order_id` bigint NOT NULL,
  `carrier` varchar(80) NOT NULL,
  `tracking_no` varchar(100) NOT NULL,
  `shipped_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`order_id`),
  UNIQUE KEY `carrier` (`carrier`,`tracking_no`),
  CONSTRAINT `shipments_ibfk_1` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `shipments` (`order_id`, `carrier`, `tracking_no`, `shipped_at`) VALUES (1, '中国邮政', 'YZ0002', '2026-12-11 08:19:14');
INSERT INTO `shipments` (`order_id`, `carrier`, `tracking_no`, `shipped_at`) VALUES (3, '顺丰速运', 'SF1761234567890', '2026-12-11 08:17:23');

DROP TABLE IF EXISTS `supplier_offers`;
CREATE TABLE `supplier_offers` (
  `supplier_id` bigint NOT NULL,
  `book_no` varchar(32) NOT NULL,
  `title` varchar(120) NOT NULL,
  `publisher` varchar(100) NOT NULL,
  `cost` decimal(8,2) NOT NULL,
  `available` int NOT NULL,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`supplier_id`,`book_no`),
  KEY `book_no` (`book_no`),
  CONSTRAINT `supplier_offers_ibfk_1` FOREIGN KEY (`supplier_id`) REFERENCES `suppliers` (`id`),
  CONSTRAINT `supplier_offers_chk_1` CHECK ((`cost` > 0)),
  CONSTRAINT `supplier_offers_chk_2` CHECK ((`available` between 0 and 100000))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787040591255', '数据库系统概论（第6版）', '高等教育出版社', '35.40', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787111258988', '编译原理（原书第2版）', '机械工业出版社', '53.40', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787111407010', '算法导论（原书第3版）', '机械工业出版社', '76.80', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787111544937', '深入理解计算机系统（原书第3版）', '机械工业出版社', '83.40', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787111555667', '数据库系统概念（原书第7版）', '机械工业出版社', '83.40', 72, '2026-12-11 08:17:48');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787111573265', '现代操作系统（原书第4版）', '机械工业出版社', '53.40', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787111636663', '计算机程序的构造和解释（原书第2版）', '机械工业出版社', '47.40', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787111696100', '计算机网络：自顶向下方法（原书第8版）', '机械工业出版社', '77.40', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787115508942', '重构：改善既有代码的设计（第2版）', '人民邮电出版社', '70.80', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787121362293', '代码大全（第2版）', '电子工业出版社', '76.80', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787121442575', '高性能MySQL（第4版）', '电子工业出版社', '60.00', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (1, '9787519821968', '设计数据密集型应用', '中国电力出版社', '76.80', 80, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (2, '9787040591255', '数据库系统概论（第6版）', '高等教育出版社', '37.76', 60, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (2, '9787111555667', '数据库系统概念（原书第7版）', '机械工业出版社', '88.96', 60, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (2, '9787115508942', '重构：改善既有代码的设计（第2版）', '人民邮电出版社', '75.52', 60, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (2, '9787121362293', '代码大全（第2版）', '电子工业出版社', '81.92', 60, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (2, '9787121442575', '高性能MySQL（第4版）', '电子工业出版社', '64.00', 60, '2026-12-11 08:15:50');
INSERT INTO `supplier_offers` (`supplier_id`, `book_no`, `title`, `publisher`, `cost`, `available`, `updated_at`) VALUES (2, '9787519821968', '设计数据密集型应用', '中国电力出版社', '81.92', 60, '2026-12-11 08:15:50');

DROP TABLE IF EXISTS `suppliers`;
CREATE TABLE `suppliers` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `account_id` bigint NOT NULL,
  `name` varchar(100) NOT NULL,
  `contact` varchar(80) NOT NULL,
  `email` varchar(200) NOT NULL,
  `phone` varchar(40) NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `account_id` (`account_id`),
  UNIQUE KEY `name` (`name`),
  CONSTRAINT `suppliers_ibfk_1` FOREIGN KEY (`account_id`) REFERENCES `accounts` (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
INSERT INTO `suppliers` (`id`, `account_id`, `name`, `contact`, `email`, `phone`) VALUES (1, 4, '青岚出版发行', '赵言', 'qinglan@example.test', '027-55500021');
INSERT INTO `suppliers` (`id`, `account_id`, `name`, `contact`, `email`, `phone`) VALUES (2, 5, '未名图书发行社', '朱桐', 'weiming@example.test', '027-55500036');

DROP VIEW IF EXISTS `v_book_catalog`;
CREATE ALGORITHM=UNDEFINED DEFINER=`paper_app`@`%` SQL SECURITY DEFINER VIEW `v_book_catalog` AS select `b`.`id` AS `id`,`b`.`book_no` AS `book_no`,`b`.`title` AS `title`,`b`.`publisher` AS `publisher`,`b`.`category` AS `category`,`b`.`price` AS `price`,`b`.`summary` AS `summary`,`b`.`contents` AS `contents`,`b`.`cover_style` AS `cover_style`,`b`.`stock` AS `stock`,`b`.`min_stock` AS `min_stock`,`b`.`shelf` AS `shelf`,`b`.`created_at` AS `created_at`,coalesce((select group_concat(`a`.`name` order by `a`.`position` ASC separator '／') from `book_authors` `a` where (`a`.`book_id` = `b`.`id`)),'') AS `author_text` from `books` `b`;
DROP VIEW IF EXISTS `v_order_status`;
CREATE ALGORITHM=UNDEFINED DEFINER=`paper_app`@`%` SQL SECURITY DEFINER VIEW `v_order_status` AS select `o`.`id` AS `id`,`o`.`customer_id` AS `customer_id`,`o`.`request_id` AS `request_id`,`o`.`address` AS `address`,`o`.`discount_percent` AS `discount_percent`,`o`.`subtotal` AS `subtotal`,`o`.`total` AS `total`,`o`.`status` AS `status`,`o`.`created_at` AS `created_at`,`a`.`name` AS `customer_name`,`s`.`carrier` AS `carrier`,`s`.`tracking_no` AS `tracking_no`,`s`.`shipped_at` AS `shipped_at`,(case when (`o`.`status` = 'shipped') then 'shipped' when exists(select 1 from (`order_lines` `l` join `books` `b` on((`b`.`id` = `l`.`book_id`))) where ((`l`.`order_id` = `o`.`id`) and (`b`.`stock` < `l`.`quantity`))) then 'backorder' else 'ready' end) AS `fulfillment` from ((`orders` `o` join `accounts` `a` on((`a`.`id` = `o`.`customer_id`))) left join `shipments` `s` on((`s`.`order_id` = `o`.`id`)));
DROP VIEW IF EXISTS `v_pending_demand`;
CREATE ALGORITHM=UNDEFINED DEFINER=`paper_app`@`%` SQL SECURITY DEFINER VIEW `v_pending_demand` AS select `l`.`book_id` AS `book_id`,sum(`l`.`quantity`) AS `quantity`,min(`o`.`created_at`) AS `oldest_order` from (`order_lines` `l` join `orders` `o` on((`o`.`id` = `l`.`order_id`))) where (`o`.`status` = 'pending') group by `l`.`book_id`;
DROP VIEW IF EXISTS `v_shortages`;
CREATE ALGORITHM=UNDEFINED DEFINER=`paper_app`@`%` SQL SECURITY DEFINER VIEW `v_shortages` AS select `b`.`id` AS `book_id`,`b`.`book_no` AS `book_no`,`b`.`title` AS `title`,`b`.`publisher` AS `publisher`,`b`.`stock` AS `stock`,`b`.`min_stock` AS `min_stock`,`s`.`supplier_id` AS `supplier_id`,`m`.`supplier_id` AS `preferred_supplier_id`,greatest(coalesce(`m`.`quantity`,0),((`b`.`min_stock` + coalesce(`d`.`quantity`,0)) - `b`.`stock`)) AS `quantity`,coalesce(`m`.`quantity`,0) AS `manual_quantity`,cast(coalesce(`d`.`quantity`,0) as signed) AS `pending_quantity`,coalesce((select sum(`p`.`quantity`) from `purchase_orders` `p` where ((`p`.`book_id` = `b`.`id`) and (`p`.`status` = 'ordered'))),0) AS `incoming_quantity`,coalesce(`m`.`registered_at`,`d`.`oldest_order`) AS `registered_at` from (((`books` `b` left join `manual_shortages` `m` on((`m`.`book_id` = `b`.`id`))) left join `v_pending_demand` `d` on((`d`.`book_id` = `b`.`id`))) left join (select `supplier_offers`.`book_no` AS `book_no`,min(`supplier_offers`.`supplier_id`) AS `supplier_id` from `supplier_offers` group by `supplier_offers`.`book_no`) `s` on((`s`.`book_no` = `b`.`book_no`))) where (greatest(coalesce(`m`.`quantity`,0),((`b`.`min_stock` + coalesce(`d`.`quantity`,0)) - `b`.`stock`)) > 0);
DROP PROCEDURE IF EXISTS `credit_account`;
DELIMITER ;;
CREATE DEFINER=`paper_app`@`%` PROCEDURE `credit_account`(IN p_id BIGINT, IN p_amount DECIMAL(12,2))
BEGIN
  DECLARE v_balance DECIMAL(12,2);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  IF p_amount IS NULL OR p_amount <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_AMOUNT';
  END IF;
  UPDATE accounts SET balance = balance + p_amount WHERE id = p_id AND role = 'customer';
  IF ROW_COUNT() = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'CUSTOMER_NOT_FOUND';
  END IF;
  SELECT balance INTO v_balance FROM accounts WHERE id = p_id;
  INSERT INTO balance_entries (account_id, amount, balance_after) VALUES (p_id, p_amount, v_balance);
  COMMIT;
END;;
DELIMITER ;
DROP PROCEDURE IF EXISTS `receive_purchase`;
DELIMITER ;;
CREATE DEFINER=`paper_app`@`%` PROCEDURE `receive_purchase`(IN p_id BIGINT)
BEGIN
  DECLARE v_book BIGINT DEFAULT NULL;
  DECLARE v_qty INT;
  DECLARE v_status VARCHAR(12);
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  SELECT book_id, quantity, status INTO v_book, v_qty, v_status
    FROM purchase_orders WHERE id = p_id FOR UPDATE;
  IF v_book IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'PURCHASE_NOT_FOUND';
  END IF;
  IF v_status = 'received' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ALREADY_RECEIVED';
  END IF;
  UPDATE books SET stock = stock + v_qty WHERE id = v_book;
  DELETE FROM manual_shortages WHERE book_id = v_book AND quantity <= v_qty;
  UPDATE manual_shortages SET quantity = quantity - v_qty WHERE book_id = v_book;
  UPDATE purchase_orders SET status = 'received', received_at = CURRENT_TIMESTAMP WHERE id = p_id;
  COMMIT;
END;;
DELIMITER ;
DROP PROCEDURE IF EXISTS `ship_order`;
DELIMITER ;;
CREATE DEFINER=`paper_app`@`%` PROCEDURE `ship_order`(IN p_id BIGINT, IN p_carrier VARCHAR(80), IN p_tracking VARCHAR(100))
BEGIN
  DECLARE v_customer BIGINT DEFAULT NULL;
  DECLARE v_total DECIMAL(12,2);
  DECLARE v_status VARCHAR(12);
  DECLARE v_balance DECIMAL(12,2);
  DECLARE v_level TINYINT;
  DECLARE v_limit DECIMAL(12,2);
  DECLARE v_book BIGINT;
  DECLARE v_qty INT;
  DECLARE v_done BOOLEAN DEFAULT FALSE;
  DECLARE v_items CURSOR FOR SELECT book_id, quantity FROM order_lines WHERE order_id = p_id ORDER BY book_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  SELECT customer_id, total, status INTO v_customer, v_total, v_status FROM orders WHERE id = p_id FOR UPDATE;
  IF v_customer IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ORDER_NOT_FOUND';
  END IF;
  IF v_status = 'shipped' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'ALREADY_SHIPPED';
  END IF;
  IF v_total <= 0 OR NOT EXISTS (SELECT 1 FROM order_lines WHERE order_id = p_id) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'EMPTY_ORDER';
  END IF;
  IF CHAR_LENGTH(TRIM(COALESCE(p_carrier, ''))) = 0 OR CHAR_LENGTH(TRIM(COALESCE(p_tracking, ''))) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INVALID_SHIPMENT';
  END IF;
  SELECT balance, credit_level, credit_limit INTO v_balance, v_level, v_limit
    FROM accounts WHERE id = v_customer AND role = 'customer' FOR UPDATE;
  IF v_done OR (v_level < 5 AND v_balance - v_total < -v_limit) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INSUFFICIENT_BALANCE';
  END IF;
  OPEN v_items;
  items: LOOP
    FETCH v_items INTO v_book, v_qty;
    IF v_done THEN LEAVE items; END IF;
    UPDATE books SET stock = stock - v_qty WHERE id = v_book AND stock >= v_qty;
    IF ROW_COUNT() <> 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'INSUFFICIENT_STOCK';
    END IF;
  END LOOP;
  CLOSE v_items;
  UPDATE accounts SET balance = balance - v_total WHERE id = v_customer;
  INSERT INTO balance_entries (account_id, order_id, amount, balance_after)
    VALUES (v_customer, p_id, -v_total, v_balance - v_total);
  INSERT INTO shipments (order_id, carrier, tracking_no) VALUES (p_id, p_carrier, p_tracking);
  UPDATE orders SET status = 'shipped' WHERE id = p_id;
  COMMIT;
END;;
DELIMITER ;
DROP TRIGGER IF EXISTS `books_inventory_insert`;
DELIMITER ;;
CREATE DEFINER=`paper_app`@`%` TRIGGER `books_inventory_insert` AFTER INSERT ON `books` FOR EACH ROW BEGIN
  IF NEW.stock > 0 THEN
    INSERT INTO inventory_movements (book_id, quantity_delta, stock_after)
      VALUES (NEW.id, NEW.stock, NEW.stock);
  END IF;
END;;
DELIMITER ;
DROP TRIGGER IF EXISTS `books_inventory_update`;
DELIMITER ;;
CREATE DEFINER=`paper_app`@`%` TRIGGER `books_inventory_update` AFTER UPDATE ON `books` FOR EACH ROW BEGIN
  IF NEW.stock <> OLD.stock THEN
    INSERT INTO inventory_movements (book_id, quantity_delta, stock_after)
      VALUES (NEW.id, NEW.stock - OLD.stock, NEW.stock);
  END IF;
END;;
DELIMITER ;
SET FOREIGN_KEY_CHECKS=1;
