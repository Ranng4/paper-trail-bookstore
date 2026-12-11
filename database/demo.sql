INSERT INTO books (book_no,title,publisher,category,price,summary,contents,cover_style,stock,min_stock,shelf,cover_url) VALUES
('9787040591255','数据库系统概论（第6版）','高等教育出版社','数据库',59.00,'王珊、杜小勇、陈红编著。以关系数据库为主线，系统讲述数据模型、SQL、完整性、安全、查询优化、恢复与并发控制。','第1章 绪论\n第2章 关系数据库\n第3章 SQL\n第4章 数据库安全性\n第5章 数据库完整性\n第6章 关系数据理论','ink',26,6,'A-01','/covers/9787040591255.png'),
('9787121442575','高性能MySQL（第4版）','电子工业出版社','数据库',100.00,'Silvia Botros、Jeremy Tinley 著。围绕 MySQL 8.0 与 InnoDB 讲解模式设计、索引、查询优化、复制、高可用与云上运维。','1 MySQL架构\n2 可靠性工程\n3 性能剖析\n4 模式设计\n5 索引\n6 查询优化','brick',8,4,'A-02','/covers/9787121442575.jpg'),
('9787111544937','深入理解计算机系统（原书第3版）','机械工业出版社','系统',139.00,'Randal E. Bryant、David R. O''Hallaron 著。从程序员视角贯通数据表示、汇编、链接、虚拟内存、并发与网络编程。','1 计算机系统漫游\n3 程序的机器级表示\n6 存储器层次结构\n9 虚拟内存\n12 并发编程','blue',12,5,'B-01','/covers/9787111544937.jpg'),
('9787111696100','计算机网络：自顶向下方法（原书第8版）','机械工业出版社','网络',129.00,'James F. Kurose、Keith W. Ross 著。从应用层出发层层向下，结合大量实验讲解协议与网络设计取舍。','1 计算机网络与因特网\n2 应用层\n3 运输层\n4 网络层\n5 链路层','slate',10,4,'C-01','/covers/9787111696100.jpg'),
('9787111407010','算法导论（原书第3版）','机械工业出版社','算法',128.00,'Thomas H. Cormen 等四人合著。以严谨的证明覆盖排序、图算法、动态规划、线性规划与 NP 完全性。','第2章 算法基础\n第4章 分治策略\n第15章 动态规划\n第22章 基本的图算法\n第34章 NP完全性','ochre',9,4,'D-01','/covers/9787111407010.png'),
('9787111636663','计算机程序的构造和解释（原书第2版）','机械工业出版社','编程',79.00,'Harold Abelson、Gerald Jay Sussman 著。以 Scheme 为语言讨论抽象、模块化、状态与环境模型、元语言抽象。','1 构造过程抽象\n2 构造数据抽象\n3 模块化、对象和状态\n4 元语言抽象','fern',7,3,'D-02','/covers/9787111636663.jpg'),
('9787111555667','数据库系统概念（原书第7版）','机械工业出版社','数据库',139.00,'Abraham Silberschatz、Henry F. Korth、S. Sudarshan 著。覆盖关系模型、SQL、范式、存储与索引、事务与并行数据库。','1 引言\n3 SQL\n7 关系数据库设计\n11 存储与文件结构\n17 事务','ink',0,5,'A-03','/covers/9787111555667.jpg'),
('9787111573265','现代操作系统（原书第4版）','机械工业出版社','系统',89.00,'Andrew S. Tanenbaum、Herbert Bos 著。讲述进程与线程、内存管理、文件系统、输入输出与虚拟化。','1 引论\n2 进程与线程\n3 内存管理\n4 文件系统\n7 虚拟化','plum',11,4,'B-02','/covers/9787111573265.jpg'),
('9787111258988','编译原理（原书第2版）','机械工业出版社','编译',89.00,'Alfred V. Aho 等四人合著。龙书经典，从词法分析到代码生成，附大量语法分析算法与优化技术。','1 引论\n3 词法分析\n4 语法分析\n6 中间代码生成\n8 代码生成','sand',6,3,'D-03','/covers/9787111258988.jpg'),
('9787115508942','重构：改善既有代码的设计（第2版）','人民邮电出版社','软件工程',118.00,'Martin Fowler 著。以具体代码坏味道驱动，给出可逐步执行的重构手法与测试保障方式。','1 重构，第一个案例\n3 代码的坏味道\n6 重构手法\n12 大型重构','ochre',14,4,'E-01','/covers/9787115508942.jpg'),
('9787121362293','代码大全（第2版）','电子工业出版社','软件工程',128.00,'Steve McConnell 著。软件构建全书，覆盖变量命名、控制结构、防御式编程、调试与集成。','第7章 高质量的子程序\n第8章 防御式编程\n第10章 使用变量的一般事项\n第23章 调试','brick',5,3,'E-02','/covers/9787121362293.jpg'),
('9787519821968','设计数据密集型应用','中国电力出版社','分布式',128.00,'Martin Kleppmann 著。讨论可靠性、可扩展性与可维护性，深入复制、分区、事务、一致性与流处理。','1 可靠性、可扩展性与可维护性\n5 复制\n6 分区\n7 事务\n11 流处理','plum',4,3,'E-03','/covers/9787519821968.jpg');

INSERT INTO book_authors (book_id,position,name) VALUES
((SELECT id FROM books WHERE book_no='9787040591255'),1,'王珊'),
((SELECT id FROM books WHERE book_no='9787040591255'),2,'杜小勇'),
((SELECT id FROM books WHERE book_no='9787040591255'),3,'陈红'),
((SELECT id FROM books WHERE book_no='9787121442575'),1,'Silvia Botros'),
((SELECT id FROM books WHERE book_no='9787121442575'),2,'Jeremy Tinley'),
((SELECT id FROM books WHERE book_no='9787111544937'),1,'Randal E. Bryant'),
((SELECT id FROM books WHERE book_no='9787111544937'),2,'David R. O''Hallaron'),
((SELECT id FROM books WHERE book_no='9787111696100'),1,'James F. Kurose'),
((SELECT id FROM books WHERE book_no='9787111696100'),2,'Keith W. Ross'),
((SELECT id FROM books WHERE book_no='9787111407010'),1,'Thomas H. Cormen'),
((SELECT id FROM books WHERE book_no='9787111407010'),2,'Charles E. Leiserson'),
((SELECT id FROM books WHERE book_no='9787111407010'),3,'Ronald L. Rivest'),
((SELECT id FROM books WHERE book_no='9787111407010'),4,'Clifford Stein'),
((SELECT id FROM books WHERE book_no='9787111636663'),1,'Harold Abelson'),
((SELECT id FROM books WHERE book_no='9787111636663'),2,'Gerald Jay Sussman'),
((SELECT id FROM books WHERE book_no='9787111555667'),1,'Abraham Silberschatz'),
((SELECT id FROM books WHERE book_no='9787111555667'),2,'Henry F. Korth'),
((SELECT id FROM books WHERE book_no='9787111555667'),3,'S. Sudarshan'),
((SELECT id FROM books WHERE book_no='9787111573265'),1,'Andrew S. Tanenbaum'),
((SELECT id FROM books WHERE book_no='9787111573265'),2,'Herbert Bos'),
((SELECT id FROM books WHERE book_no='9787111258988'),1,'Alfred V. Aho'),
((SELECT id FROM books WHERE book_no='9787111258988'),2,'Monica S. Lam'),
((SELECT id FROM books WHERE book_no='9787111258988'),3,'Ravi Sethi'),
((SELECT id FROM books WHERE book_no='9787115508942'),1,'Martin Fowler'),
((SELECT id FROM books WHERE book_no='9787121362293'),1,'Steve McConnell'),
((SELECT id FROM books WHERE book_no='9787519821968'),1,'Martin Kleppmann');

INSERT INTO book_keywords (book_id,position,keyword)
SELECT id,1,CASE book_no WHEN '9787040591255' THEN '关系数据库' WHEN '9787121442575' THEN 'InnoDB'
  WHEN '9787111544937' THEN '汇编' WHEN '9787111696100' THEN 'TCP/IP'
  WHEN '9787111407010' THEN '算法分析' WHEN '9787111636663' THEN 'Scheme'
  WHEN '9787111555667' THEN '事务' WHEN '9787111573265' THEN '进程'
  WHEN '9787111258988' THEN '语法分析' WHEN '9787115508942' THEN '重构'
  WHEN '9787121362293' THEN '软件构建' ELSE '分布式系统' END
FROM books;
INSERT INTO book_keywords (book_id,position,keyword)
SELECT id,2,CASE book_no WHEN '9787040591255' THEN 'SQL' WHEN '9787121442575' THEN '索引'
  WHEN '9787111544937' THEN '虚拟内存' WHEN '9787111696100' THEN '拥塞控制'
  WHEN '9787111555667' THEN '范式' WHEN '9787111573265' THEN '内存管理'
  WHEN '9787111258988' THEN '编译优化' WHEN '9787115508942' THEN '代码坏味道'
  WHEN '9787121362293' THEN '防御式编程' ELSE '复制' END
FROM books WHERE book_no IN ('9787040591255','9787121442575','9787111544937','9787111696100','9787111555667','9787111573265','9787111258988','9787115508942','9787121362293','9787519821968');

INSERT INTO book_volumes (book_id,volume_no,title)
SELECT b.id,v.n,v.title FROM books b CROSS JOIN (SELECT 1 AS n,'基础篇' AS title UNION ALL SELECT 2,'进阶篇') v
WHERE b.book_no='9787040591255';

INSERT INTO suppliers (account_id,name,contact,email,phone)
SELECT id,'青岚出版发行','赵言','qinglan@example.test','027-55500021' FROM accounts WHERE username='supply';
INSERT INTO suppliers (account_id,name,contact,email,phone)
SELECT id,'未名图书发行社','朱桐','weiming@example.test','027-55500036' FROM accounts WHERE username='supply2';

INSERT INTO supplier_offers (supplier_id,book_no,title,publisher,cost,available)
SELECT s.id,b.book_no,b.title,b.publisher,ROUND(b.price*0.60,2),80
FROM suppliers s CROSS JOIN books b WHERE s.name='青岚出版发行';
INSERT INTO supplier_offers (supplier_id,book_no,title,publisher,cost,available)
SELECT s.id,b.book_no,b.title,b.publisher,ROUND(b.price*0.64,2),60
FROM suppliers s CROSS JOIN books b WHERE s.name='未名图书发行社' AND b.category IN ('数据库','软件工程','分布式');

INSERT INTO manual_shortages (book_id,supplier_id,quantity)
SELECT b.id,s.id,8 FROM books b CROSS JOIN suppliers s WHERE b.book_no='9787111555667' AND s.name='青岚出版发行';

UPDATE accounts SET balance=300,credit_level=3,credit_limit=120 WHERE username='reader';
UPDATE accounts SET balance=85 WHERE username='reader2';
INSERT INTO balance_entries (account_id,amount,balance_after)
SELECT id,balance,balance FROM accounts WHERE username IN ('reader','reader2');

INSERT INTO orders (customer_id,request_id,address,discount_percent,subtotal,total,created_at)
SELECT id,'cb6370a5-ef67-45af-a597-cb248ac25001',address,15,128,108.80,NOW()-INTERVAL 2 DAY FROM accounts WHERE username='reader';
INSERT INTO order_lines (order_id,book_id,book_title,quantity,unit_price)
SELECT o.id,b.id,b.title,1,b.price FROM orders o CROSS JOIN books b
WHERE o.request_id='cb6370a5-ef67-45af-a597-cb248ac25001' AND b.book_no='9787111407010';
INSERT INTO orders (customer_id,request_id,address,discount_percent,subtotal,total,created_at)
SELECT id,'cb6370a5-ef67-45af-a597-cb248ac25002',address,10,118,106.20,NOW()-INTERVAL 1 DAY FROM accounts WHERE username='reader2';
INSERT INTO order_lines (order_id,book_id,book_title,quantity,unit_price)
SELECT o.id,b.id,b.title,2,b.price FROM orders o CROSS JOIN books b
WHERE o.request_id='cb6370a5-ef67-45af-a597-cb248ac25002' AND b.book_no='9787040591255';

INSERT INTO quote_requests (customer_id,query_text,note)
SELECT id,'《数据库系统实现》','想确认是否有杨冬青译本的在售渠道。' FROM accounts WHERE username='reader';
