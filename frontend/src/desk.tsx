import { Children, cloneElement, isValidElement, useEffect, useState, type ReactNode } from 'react'
import { ArrowRight, BookOpen, Boxes, ClipboardList, LayoutDashboard, MessageSquareText, PackageCheck, Plus, Search, Truck, Users, Warehouse } from 'lucide-react'
import { date, fulfillmentLabels, purchaseNumber, send, useLoad, yuan, type Offer, type Order, type Purchase, type Quote, type Shortage, type StockBook, type Supplier, type User } from './api'
import { BookEditor, CustomerEditor, OfferEditor, PurchaseEditor, ShipEditor, ShortageEditor, StockEditor, SupplierEditor } from './desk-forms'
import { Empty, Failure, Field, FormDialog, Loading, Modal, OrderList, Pill } from './ui'

const pages = [
  { slug: '', title: '工作概览', icon: LayoutDashboard },
  { slug: '/inventory', title: '目录与库存', icon: Boxes },
  { slug: '/purchases', title: '缺书与采购', icon: ClipboardList },
  { slug: '/orders', title: '订单与发货', icon: Truck },
  { slug: '/customers', title: '客户与信用', icon: Users },
  { slug: '/suppliers', title: '供应商', icon: Warehouse },
  { slug: '/quotes', title: '询价单', icon: MessageSquareText },
]

type Dialog =
  | { type: 'book'; id?: number }
  | { type: 'stock'; book: StockBook }
  | { type: 'shortage' }
  | { type: 'purchase'; shortage: Shortage }
  | { type: 'receive'; purchase: Purchase }
  | { type: 'ship'; order: Order }
  | { type: 'deposit' | 'credit'; user: User }
  | { type: 'supplier'; supplier?: Supplier }
  | { type: 'offers'; supplier: Supplier }
  | { type: 'quote'; quote: Quote }

function Table({ columns, children }: { columns: string[]; children: ReactNode }) {
  const content = Children.map(children, row => {
    if (!isValidElement<{ children: ReactNode }>(row)) return row
    return cloneElement(row, {}, Children.map(row.props.children, (cell, index) => {
      if (!isValidElement<{ children: ReactNode; 'data-label'?: string }>(cell)) return cell
      return cloneElement(cell, { 'data-label': columns[index] }, <div className="cell-value">{cell.props.children}</div>)
    }))
  })
  return <div className="table-scroll" tabIndex={0} role="region" aria-label="业务记录"><table role="table">
    <thead><tr>{columns.map(column => <th scope="col" key={column}>{column}</th>)}</tr></thead><tbody>{content}</tbody>
  </table></div>
}

function Records<T>({ load, empty, children }: { load: ReturnType<typeof useLoad<T[]>>; empty: string; children: (data: T[]) => ReactNode }) {
  return <><Failure message={load.error} retry={load.reload}/>{!load.data && load.pending && <Loading/>}
    {load.data && (load.data.length ? children(load.data) : <Empty title={empty}/>)}</>
}

function OfferTable({ offers, edit, remove }: { offers: Offer[]; edit?: (offer: Offer) => void; remove?: (offer: Offer) => void }) {
  return offers.length ? <Table columns={['书目', '出版社', '供货价', '可供', ...(edit ? ['操作'] : [])]}>
    {offers.map(offer => <tr key={offer.book_no}><td><strong>{offer.title}</strong><small className="mono">{offer.book_no}</small></td>
      <td>{offer.publisher}</td><td>{yuan(offer.cost)}</td><td>{offer.available} 册</td>
      {edit && <td><div className="row"><button className="button outline" onClick={() => edit(offer)}>编辑</button>
        <button className="button text-button" onClick={() => remove?.(offer)}>撤回</button></div></td>}</tr>)}
  </Table> : <Empty title="暂无供货书目"/>
}

export function Desk({ user, path, search: query, navigate, notify }: {
  user: User; path: string; search: string; navigate: (path: string) => void; notify: (message: string) => void
}) {
  const [revision, setRevision] = useState(0)
  const [dialog, setDialog] = useState<Dialog>()
  const [filters, setFilters] = useState<Record<string, string>>({})
  useEffect(() => {
    const closeOnBack = () => setDialog(undefined)
    window.addEventListener('popstate', closeOnBack)
    return () => window.removeEventListener('popstate', closeOnBack)
  }, [])
  const page = pages.find(page => `/desk${page.slug}` === path) || pages[0]
  const params = new URLSearchParams(query)
  const status = params.get('status') || 'all'
  const procurement = params.get('tab') === 'purchases' ? 'purchases' : 'shortages'
  const books = params.get('books')?.split(',').map(Number).filter(Number.isSafeInteger) || []
  const overview = page.slug === ''
  const buying = page.slug === '/purchases'
  const supplying = page.slug === '/suppliers'
  const inventory = useLoad<StockBook[]>(overview || page.slug === '/inventory' || dialog?.type === 'shortage' ? '/staff/inventory' : null, revision)
  const shortages = useLoad<Shortage[]>(overview || buying ? '/staff/shortages' : null, revision)
  const purchases = useLoad<Purchase[]>(overview || buying ? '/staff/purchases' : null, revision)
  const orders = useLoad<Order[]>(overview || page.slug === '/orders' ? '/staff/orders' : null, revision)
  const customers = useLoad<User[]>(page.slug === '/customers' ? '/staff/customers' : null, revision)
  const suppliers = useLoad<Supplier[]>(supplying || dialog?.type === 'shortage' ? '/staff/suppliers' : null, revision)
  const offers = useLoad<Offer[]>(supplying || buying ? '/staff/offers' : null, revision)
  const quotes = useLoad<Quote[]>(page.slug === '/quotes' ? '/staff/quotes' : null, revision)
  const close = () => setDialog(undefined)
  const done = (message: string) => { close(); setRevision(value => value + 1); notify(message) }
  const actions = { close, done }
  const filter = filters[path] || ''
  const match = (value: string) => value.toLocaleLowerCase().includes(filter.trim().toLocaleLowerCase())
  function go(slug: string) { close(); navigate(`/desk${slug}`) }
  const restock = (order: Order) => go(`/purchases?books=${order.items.map(item => item.book_id).join(',')}`)
  const search = (label: string) => <label className="searchbox desk-search"><Search size={18}/><input aria-label={label} placeholder={label}
    value={filter} onChange={event => setFilters({ ...filters, [path]: event.target.value })}/></label>
  const title = (name: string, actions?: ReactNode) => <div className="page-head desk-title"><h1>{name}</h1>{actions}</div>
  return <div className="desk-layout">
    <aside className="desk-sidebar"><div className="side-group"><h2>业务管理</h2>
      {pages.map(item => <button key={item.slug} className={`side-link ${page.slug === item.slug ? 'selected' : ''}`}
        aria-current={page.slug === item.slug ? 'page' : undefined} onClick={() => go(item.slug)}><item.icon size={18}/><span>{item.title}</span></button>)}</div></aside>
    <main className="desk-main" id="main" tabIndex={-1}>
      {page.slug === '' && <>
        <div className="desk-feature"><div><h1>工作概览</h1><p>当前员工：{user.name}</p></div><BookOpen className="desk-feature-icon" aria-hidden="true"/></div>
        <div className="metric-grid">
          {[
            { label: '在册书目', value: inventory.data?.length, slug: '/inventory', icon: Boxes },
            { label: '缺书书目', value: shortages.data?.length, slug: '/purchases', icon: ClipboardList },
            { label: '待入库采购', value: purchases.data?.filter(item => item.status === 'ordered').length, slug: '/purchases?tab=purchases&status=ordered', icon: PackageCheck },
            { label: '未发货订单', value: orders.data?.filter(item => item.status === 'pending').length, slug: '/orders?status=pending', icon: Truck },
          ].map(metric => <button className="metric" key={metric.label} onClick={() => go(metric.slug)}>
            <metric.icon size={19}/><span>{metric.label}</span><strong>{metric.value ?? '—'}</strong><ArrowRight size={17}/></button>)}
        </div>
        <Failure message={inventory.error || shortages.error || purchases.error || orders.error} retry={() => setRevision(value => value + 1)}/>
        <section><div className="section-heading"><h2>最近订单</h2><button className="button outline" onClick={() => go('/orders')}>查看全部 <ArrowRight size={16}/></button></div>
          {orders.data ? <OrderList orders={orders.data.slice(0, 4)} staff restock={restock} ship={order => setDialog({ type: 'ship', order })}/> : orders.pending && <Loading/>}</section>
      </>}
      {page.slug === '/inventory' && <>
        {title(page.title, <button className="button primary" onClick={() => setDialog({ type: 'book' })}><Plus size={19}/> 新书入册</button>)}
        <div className="desk-tools">{search('按书名、书号、作者或出版社检索')}</div>
        <Records load={inventory} empty="暂无书目">{items => {
          const found = items.filter(book => match(`${book.title} ${book.book_no} ${book.publisher} ${book.author_text}`))
          return found.length ? <Table columns={['书目', '作者与出版社', '标价', '库存 / 阈值', '架位', '操作']}>{found.map(book =>
            <tr key={book.id}><td><strong>{book.title}</strong><small className="mono">{book.book_no}</small></td>
              <td>{book.author_text}<small>{book.publisher}</small></td><td>{yuan(book.price)}</td>
              <td><Pill tone={book.stock < book.min_stock ? 'amber' : 'green'}>{book.stock} / {book.min_stock} 册</Pill></td>
              <td className="mono">{book.shelf || '—'}</td><td><div className="row">
                <button className="button outline" onClick={() => setDialog({ type: 'book', id: book.id })}>编辑</button>
                <button className="button outline" onClick={() => setDialog({ type: 'stock', book })}>库存流水</button></div></td></tr>)}</Table>
            : <Empty title="没有匹配的书目"/>
        }}</Records>
      </>}
      {page.slug === '/purchases' && <>
        {title(page.title, <button className="button primary" onClick={() => setDialog({ type: 'shortage' })}><Plus size={19}/> 登记缺书</button>)}
        <div className="switch-row"><button className={procurement === 'shortages' ? 'selected' : ''} aria-pressed={procurement === 'shortages'} onClick={() => go('/purchases')}>缺书登记</button>
          <button className={procurement === 'purchases' ? 'selected' : ''} aria-pressed={procurement === 'purchases'} onClick={() => go('/purchases?tab=purchases')}>采购单</button></div>
        {books.length > 0 && <div className="context-bar"><span>{procurement === 'shortages' ? '仅显示关联书目的缺书记录' : '仅显示关联书目的采购单'}</span>
          <button className="button outline" onClick={() => go(procurement === 'shortages' ? '/purchases' : '/purchases?tab=purchases')}>显示全部</button></div>}
        {procurement === 'purchases' && <div className="desk-tools"><label className="check-control">
          <input type="checkbox" checked={status === 'ordered'} onChange={event =>
            go(`/purchases?tab=purchases${event.target.checked ? '&status=ordered' : ''}${books.length ? '&books=' + books.join(',') : ''}`)}/>仅看待入库
        </label></div>}
        {procurement === 'shortages' ? <Records load={shortages} empty="暂无缺书记录">{items => {
          const matching = items.filter(item => !books.length || books.includes(item.book_id))
          return matching.length ? <Table columns={['书目', '需求来源', '缺书数量', '在途', '登记时间', '操作']}>
          {matching.map(item => <tr key={item.book_id}><td><strong>{item.title}</strong><small>{item.book_no} / {item.publisher}</small></td>
            <td><div className="row">{item.manual_quantity > 0 && <Pill tone="amber">人工登记</Pill>}
              {item.pending_quantity > item.stock && <Pill tone="amber">订货缺口</Pill>}
              {item.stock < item.min_stock && <Pill tone="neutral">低库存</Pill>}
              {item.manual_quantity === 0 && item.pending_quantity <= item.stock && item.stock >= item.min_stock && <Pill tone="neutral">补足安全库存</Pill>}</div></td>
            <td>{item.quantity} 册</td><td>{item.incoming_quantity} 册</td><td>{date(item.registered_at)}</td>
            <td>{item.incoming_quantity >= item.quantity
              ? <button className="button outline" onClick={() => go(`/purchases?tab=purchases&status=ordered&books=${item.book_id}`)}>查看在途采购</button>
              : <button className="button outline" onClick={() => setDialog({ type: 'purchase', shortage: item })}>生成采购单</button>}</td></tr>)}
          </Table> : <Empty title="该订单关联书目暂无缺书需求"/>
        }}</Records> : <Records load={purchases} empty={status === 'ordered' ? '没有待入库的采购单' : '暂无采购单'}>{items => {
          const matching = items.filter(item => (status !== 'ordered' || item.status === 'ordered') && (!books.length || books.includes(item.book_id)))
          return matching.length ? <Table columns={['采购单号', '书目 / 供应商', '数量', '采购金额', '状态', '操作']}>
          {matching.map(item => <tr key={item.id}><td><strong className="mono">{purchaseNumber(item.id)}</strong><small>{date(item.created_at)}</small></td>
            <td><strong>{item.title}</strong><small>{item.supplier_name}</small></td><td>{item.quantity} 册</td>
            <td>{yuan(Number(item.unit_cost) * item.quantity)}</td><td><Pill tone={item.status === 'received' ? 'green' : 'amber'}>{item.status === 'received' ? '已入库' : '待入库'}</Pill></td>
            <td>{item.status === 'ordered' ? <button className="button outline" onClick={() => setDialog({ type: 'receive', purchase: item })}>确认到货</button> : date(item.received_at)}</td></tr>)}
          </Table> : <Empty title="没有符合筛选条件的采购单"/>
        }}</Records>}
      </>}
      {page.slug === '/orders' && <>
        {title(page.title)}
        <div className="switch-row">{Object.entries({ all: '全部', pending: '未发货', ...fulfillmentLabels }).map(([value, label]) => <button
          key={value} aria-pressed={status === value} className={status === value ? 'selected' : ''} onClick={() => go(value === 'all' ? '/orders' : `/orders?status=${value}`)}>{label}</button>)}</div>
        <Records load={orders} empty="暂无订单">{items => <OrderList orders={items.filter(item => status === 'all' || item.fulfillment === status || (status === 'pending' && item.status === 'pending'))}
          empty="没有符合筛选条件的订单" staff restock={restock} ship={order => setDialog({ type: 'ship', order })}/>}</Records>
      </>}
      {page.slug === '/customers' && <>
        {title(page.title)}<div className="desk-tools">{search('按客户姓名或账号检索')}</div>
        <Records load={customers} empty="暂无客户">{items => {
          const found = items.filter(user => match(`${user.name} ${user.username}`))
          return found.length ? <Table columns={['客户', '收货地址', '账户余额', '信用等级', '透支额度', '操作']}>
            {found.map(user => <tr key={user.id}><td><strong>{user.name}</strong><small>{user.username}</small></td><td>{user.address}</td>
              <td>{yuan(user.balance)}</td><td><Pill>第 {user.credit_level} 级</Pill></td>
              <td>{user.credit_level === 5 ? '不限' : yuan(user.credit_limit)}</td>
              <td><div className="row"><button className="button outline" onClick={() => setDialog({ type: 'deposit', user })}>入账</button>
                <button className="button outline" onClick={() => setDialog({ type: 'credit', user })}>调整信用</button></div></td></tr>)}
          </Table> : <Empty title="没有匹配的客户"/>
        }}</Records>
      </>}
      {page.slug === '/suppliers' && <>
        {title(page.title, <button className="button primary" onClick={() => setDialog({ type: 'supplier' })}><Plus size={19}/> 添加供应商</button>)}
        <Records load={suppliers} empty="暂无供应商">{items => <Table columns={['供应商', '联系人', '联系方式', '在供书目', '操作']}>
          {items.map(supplier => <tr key={supplier.id}><td><strong>{supplier.name}</strong><small>{supplier.username}</small></td>
            <td>{supplier.contact}</td><td>{supplier.email}<small>{supplier.phone}</small></td>
            <td>{offers.data?.filter(offer => offer.supplier_id === supplier.id).length ?? '—'}</td>
            <td><div className="row"><button className="button outline" onClick={() => setDialog({ type: 'offers', supplier })}>供货目录</button>
              <button className="button outline" onClick={() => setDialog({ type: 'supplier', supplier })}>编辑</button></div></td></tr>)}
        </Table>}</Records>
      </>}
      {page.slug === '/quotes' && <>
        {title(page.title)}
        <Records load={quotes} empty="暂无询价">{items => <Table columns={['询价书目', '客户 / 时间', '状态', '操作']}>
          {items.map(quote => <tr key={quote.id}><td><strong>{quote.query_text}</strong><small>{quote.note}</small></td>
            <td>{quote.customer_name}<small>{date(quote.created_at)}</small></td>
            <td><Pill tone={quote.reply ? 'green' : 'amber'}>{quote.reply ? '已回复' : '待回复'}</Pill></td>
            <td><button className="button outline" onClick={() => setDialog({ type: 'quote', quote })}>{quote.reply ? '编辑回复' : '回复'}</button></td></tr>)}
        </Table>}</Records>
      </>}
    </main>
    {dialog?.type === 'book' && <BookEditor id={dialog.id} {...actions}/>}
    {dialog?.type === 'stock' && <StockEditor book={dialog.book} {...actions}/>}
    {dialog?.type === 'shortage' && (inventory.data && suppliers.data
      ? <ShortageEditor books={inventory.data} suppliers={suppliers.data} {...actions}/>
      : <Modal title="登记缺书" close={close}><Failure message={inventory.error || suppliers.error} retry={() => { inventory.reload(); suppliers.reload() }}/>
        {(inventory.pending || suppliers.pending) && <Loading label="正在读取书目和供应商…"/>}</Modal>)}
    {dialog?.type === 'purchase' && (offers.data && !offers.pending && !offers.error
      ? <PurchaseEditor shortage={dialog.shortage} offers={offers.data} close={close} done={message => {
        done(message); go('/purchases?tab=purchases&status=ordered')
      }}/>
      : <Modal title="生成采购单" close={close}><Failure message={offers.error} retry={offers.reload}/>
        {offers.pending && <Loading label="正在查询供应商报价…"/>}</Modal>)}
    {dialog?.type === 'receive' && <FormDialog title="确认采购到货" submitLabel="确认入库" close={close} onSubmit={async () => {
      await send(`/staff/purchases/${dialog.purchase.id}/receive`); done('采购已入库，库存和缺书记录已更新')
    }}><p>将《{dialog.purchase.title}》{dialog.purchase.quantity} 册计入库存。</p></FormDialog>}
    {dialog?.type === 'ship' && <ShipEditor order={dialog.order} {...actions}/>}
    {(dialog?.type === 'deposit' || dialog?.type === 'credit') && <CustomerEditor user={dialog.user} mode={dialog.type} {...actions}/>}
    {dialog?.type === 'supplier' && <SupplierEditor supplier={dialog.supplier} {...actions}/>}
    {dialog?.type === 'offers' && <Modal title={`${dialog.supplier.name} · 供货目录`} close={close} wide>
      <Failure message={offers.error} retry={offers.reload}/>{offers.data ? <OfferTable offers={offers.data.filter(item => item.supplier_id === dialog.supplier.id)}/> : offers.pending && <Loading/>}
    </Modal>}
    {dialog?.type === 'quote' && <FormDialog title={`询价回复 · ${dialog.quote.query_text}`} submitLabel="发送回复" close={close} onSubmit={async data => {
      await send(`/staff/quotes/${dialog.quote.id}`, { reply: data.get('reply'), quoted_price: data.get('price') || null }, 'PUT'); done('询价回复已发布')
    }}><p className="muted">{dialog.quote.note}</p>
      <Field label="回复内容"><textarea name="reply" required maxLength={400} defaultValue={dialog.quote.reply || ''}/></Field>
      <Field label="报价（元，可留空）"><input name="price" type="number" min="0.01" max="999999.99" step="0.01" defaultValue={dialog.quote.quoted_price || ''}/></Field>
    </FormDialog>}
  </div>
}

export function SupplierPortal({ user, notify }: { user: User; notify: (message: string) => void }) {
  const [editing, setEditing] = useState<Offer | null>()
  const [removing, setRemoving] = useState<Offer>()
  const offers = useLoad<Offer[]>('/supplier/offers')
  const done = (message: string) => { setEditing(undefined); setRemoving(undefined); notify(message); offers.reload() }
  return <main className="content-page" id="main">
    <div className="page-head desk-title"><div><span className="eyebrow">{user.name}</span><h1>我的供货目录</h1></div>
      <button className="button primary" onClick={() => setEditing(null)}><Plus size={19}/> 发布供货</button></div>
    <Records load={offers} empty="暂无供货书目">{data => <OfferTable offers={data} edit={setEditing} remove={setRemoving}/>}</Records>
    {editing !== undefined && <OfferEditor offer={editing || undefined} close={() => setEditing(undefined)} done={done}/>}
    {removing && <FormDialog title="撤回供货信息" submitLabel="确认撤回" close={() => setRemoving(undefined)} onSubmit={async () => {
      await send(`/supplier/offers/${encodeURIComponent(removing.book_no)}`, {}, 'DELETE'); done('供货信息已撤回')
    }}><p>从当前供货目录撤回《{removing.title}》。已生成的采购单仍可到货入库。</p></FormDialog>}
  </main>
}
