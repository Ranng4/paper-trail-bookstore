import { useEffect, useMemo, useRef, useState, type FormEvent } from 'react'
import { ArrowDownUp, ArrowLeft, ArrowRight, Binary, Bookmark, Boxes, Braces, ChevronLeft, ChevronRight, CircleHelp, Cpu, Database, LibraryBig, Minus, Network, Plus, Search, ShoppingBag, SlidersHorizontal, Wrench, X } from 'lucide-react'
import { api, ApiRequestError, date, send, useLoad, yuan, type Book, type BookDetail, type Catalog, type CheckoutQuote, type Ledger, type Order, type Quote, type Session } from './api'
import { Cover, Empty, Failure, Field, FormDialog, Loading, Modal, OrderList, Pill } from './ui'

type StoreProps = {
  active: boolean; href: string; revision: number
  add: (book: Book) => boolean; open: (id: number) => void; ask: (query: string) => void
  navigate: (href: string, preserveScroll?: boolean) => void
}
const categoryIcons = { 数据库: Database, 系统: Cpu, 网络: Network, 算法: Binary, 编程: Braces, 编译: Wrench, 软件工程: Boxes, 分布式: Network }
const searchFields = [['all', '全部字段'], ['title', '书名'], ['author', '作者'], ['publisher', '出版社'], ['book_no', '书号'], ['keyword', '关键词']]
const sortOptions = [['curated', '默认排序'], ['newest', '最近入册'], ['price_asc', '价格从低到高'], ['price_desc', '价格从高到低']]

export function Store({ active, href, add, open, ask, navigate, revision }: StoreProps) {
  const params = new URL(href, location.origin).searchParams
  const search = params.get('q') || ''
  const category = params.get('category') || ''
  const field = searchFields.find(([value]) => params.get('field') === value)?.[0] || 'all'
  const position = field === 'author' && /^[1-4]$/.test(params.get('author_position') || '') ? params.get('author_position')! : ''
  const stock = params.get('in_stock') === 'true'
  const sort = sortOptions.find(([value]) => params.get('sort') === value)?.[0] || 'curated'
  const page = Math.max(1, Number.parseInt(params.get('page') || '1', 10) || 1)
  const [query, setQuery] = useState(search)
  const [filtersOpen, setFiltersOpen] = useState(false)
  const [categories, setCategories] = useState<Catalog['categories']>([])
  const request = new URLSearchParams({ q: search, category, field, sort, page: String(page), in_stock: String(stock) })
  if (position) request.set('author_position', position)
  const result = useLoad<Catalog>(`/books?${request}`, revision)
  useEffect(() => { setQuery(search) }, [search])
  useEffect(() => { if (result.data) setCategories(result.data.categories) }, [result.data])

  const sections = result.data?.categories || categories
  const featured = !search && !category && !stock && field === 'all' && sort === 'curated' && page === 1 ? result.data?.featured : null
  const totalPages = Math.ceil((result.data?.total || 0) / 12)
  function update(values: Record<string, string>, paging = false) {
    const next = new URLSearchParams(params)
    if (!paging) next.delete('page')
    Object.entries(values).forEach(([key, value]) => value ? next.set(key, value) : next.delete(key))
    navigate(next.size ? `/?${next}` : '/', !paging)
    if (paging) document.getElementById('booklist')?.scrollIntoView({ block: 'start' })
  }
  function find(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    update({ q: query.trim() })
  }
  function reset() {
    setQuery('')
    navigate('/', true)
  }
  const chips = [
    { label: category, clear: () => update({ category: '' }) },
    { label: field !== 'all' ? searchFields.find(([value]) => field === value)?.[1] : '', clear: () => update({ field: '', author_position: '' }) },
    { label: position && `第 ${position} 作者`, clear: () => update({ author_position: '' }) },
    { label: stock && '仅看现货', clear: () => update({ in_stock: '' }) },
  ].filter(chip => Boolean(chip.label))

  return <div className="store-layout">
    <aside className="store-sidebar" aria-label="书目分类">
      <div className="side-group">
        <h2>分类浏览</h2>
        <button className={`side-link ${!category ? 'selected' : ''}`} aria-pressed={!category} onClick={() => update({ category: '' })}>
          <LibraryBig size={18} /><span>全部书目</span><small>{sections.length ? sections.reduce((sum, item) => sum + item.count, 0) : '—'}</small>
        </button>
        {sections.map(item => {
          const Icon = categoryIcons[item.category as keyof typeof categoryIcons] || Bookmark
          return <button key={item.category} className={`side-link ${category === item.category ? 'selected' : ''}`}
            aria-pressed={category === item.category} onClick={() => update({ category: item.category })}>
            <Icon size={18} /><span>{item.category}</span><small>{item.count}</small>
          </button>
        })}
      </div>
    </aside>
    <main className="store-main" id={active ? 'main' : undefined} tabIndex={-1}>
      <div className="section-heading catalog-heading">
        <h1>浏览书架</h1>
        <button className="button outline" onClick={() => ask(query)}><CircleHelp size={17}/> 找书询价</button>
      </div>
      <div className="catalog-tools">
        <form className="searchbox" onSubmit={find} role="search"><Search aria-hidden="true" size={19} />
          <input aria-label="搜索书目" placeholder="书名、作者、书号或关键词" value={query} maxLength={120} onChange={e => setQuery(e.target.value)} />
          {(query || search) && <button type="button" className="icon-button" aria-label="清除搜索" onClick={() => { setQuery(''); update({ q: '' }) }}><X size={16} /></button>}
          <button className="button search-run">搜索</button>
        </form>
        <button className={`button outline filter-toggle ${filtersOpen ? 'is-active' : ''}`} aria-controls="book-filters" aria-expanded={filtersOpen}
          onClick={() => setFiltersOpen(value => !value)}><SlidersHorizontal size={17} /> 筛选</button>
        <label className="sort-control"><ArrowDownUp size={17} aria-hidden="true" /><select aria-label="书目排序" value={sort}
          onChange={e => update({ sort: e.target.value === 'curated' ? '' : e.target.value })}>
          {sortOptions.map(([value, label]) => <option value={value} key={value}>{label}</option>)}
        </select></label>
      </div>
      <div className="filter-bar" id="book-filters" hidden={!filtersOpen}>
        <Field label="检索字段"><select value={field} onChange={e => update({ field: e.target.value === 'all' ? '' : e.target.value, author_position: '' })}>
          {searchFields.map(([value, label]) => <option value={value} key={value}>{label}</option>)}
        </select></Field>
        {field === 'author' && <Field label="作者顺序"><select value={position} onChange={e => update({ author_position: e.target.value })}>
          <option value="">不限顺序</option>{[1,2,3,4].map(value => <option key={value} value={value}>第 {value} 作者</option>)}
        </select></Field>}
        <label className="check-control"><input type="checkbox" checked={stock} onChange={e => update({ in_stock: e.target.checked ? 'true' : '' })} />仅看现货</label>
        <button className="button text-button" onClick={reset}>清除搜索和筛选</button>
      </div>
      {chips.length > 0 && <div className="applied-filters" aria-label="当前筛选">
        {chips.map(chip => <button className="button filter-chip" key={String(chip.label)} onClick={chip.clear} aria-label={`移除筛选 ${chip.label}`}>{chip.label}<X size={14}/></button>)}
      </div>}
      {featured && <section className="feature" aria-labelledby="featured-title">
        <div className="feature-art"><Cover book={featured} className="feature-cover"/></div>
        <div className="feature-copy"><p className="feature-label">本期选书</p>
          <h2 id="featured-title">{featured.title}</h2>
          <p className="feature-description">{featured.summary}</p>
          <button className="button feature-button" onClick={() => open(featured.id)}>查看这本书</button>
        </div>
      </section>}
      <section id="booklist" className="booklist" aria-labelledby="catalog-results">
        <div className="section-heading result-heading"><h2 id="catalog-results">{search ? '搜索结果' : category || '全部书目'}</h2>
          <p role="status">{result.data && !result.pending ? `共 ${result.data.total} 种书` : ''}</p>
        </div>
        <Failure message={result.error} retry={result.reload} />
        {!result.data && result.pending && <Loading label="正在加载书架…" />}
        {result.data && <div aria-busy={result.pending}>
          {result.data.books.length ? <div className="book-grid">{result.data.books.map(book => <article className="book-card" key={book.id}>
            <button className={`book-stage stage-${book.cover_style}`} onClick={() => open(book.id)} aria-label={`查看《${book.title}》`}>
              <Cover book={book} /><span className="stage-arrow"><ArrowRight size={17} /></span>
            </button>
            <div className="book-info"><div className="book-meta"><span>{book.category}</span>
              <span className={book.stock ? 'stock-text' : 'stock-backorder'}><i/>{book.stock ? '现货' : '可预订'}</span></div>
              <button className="title-link" onClick={() => open(book.id)}>{book.title}</button>
              <p className="book-byline">{book.author_text} / {book.publisher}</p>
              <div className="card-bottom"><strong>{yuan(book.price)}</strong>
                <button className="add-button" onClick={() => add(book)} aria-label={`将《${book.title}》加入购物袋`} title="加入购物袋"><Plus size={22} /></button></div>
            </div>
          </article>)}</div> : !result.pending && <Empty title={search ? `未找到“${search}”` : '没有符合筛选条件的书'}>
            <div className="row"><button className="button outline" onClick={reset}>查看全部书目</button>
              {search && <button className="button primary" onClick={() => ask(search)}>向书店询价</button>}</div>
          </Empty>}
          {totalPages > 1 && <nav className="pagination" aria-label="书架分页">
            <button className="icon-button" aria-label="上一页" disabled={result.data.page <= 1 || result.pending} onClick={() => update({ page: String(result.data!.page - 1) }, true)}><ChevronLeft size={20}/></button>
            <span>第 {result.data.page} / {totalPages} 页</span>
            <button className="icon-button" aria-label="下一页" disabled={result.data.page >= totalPages || result.pending} onClick={() => update({ page: String(result.data!.page + 1) }, true)}><ChevronRight size={20}/></button>
          </nav>}
        </div>}
      </section>
    </main>
  </div>
}

export function BookModal({ id, close, add, openCart, search }: {
  id: number; close: () => void; add: (book: Book) => boolean; openCart: () => void; search: (keyword: string) => void
}) {
  const book = useLoad<BookDetail>(`/books/${id}`)
  const [added, setAdded] = useState(0)
  const [limit, setLimit] = useState(false)
  return <Modal title="书目信息" close={close} wide>
    <Failure message={book.error} retry={book.reload} />
    {!book.data && !book.error && <Loading />}
    {book.data && <div className="book-detail">
      <div className={`book-stage stage-${book.data.cover_style}`}><Cover book={book.data} /></div>
      <div><Pill tone={book.data.stock ? 'green' : 'amber'}>{book.data.stock ? `现货 ${book.data.stock} 册` : '可预订 · 补货后发出'}</Pill>
        <h3>{book.data.title}</h3><p>{book.data.summary}</p>
        <dl className="definition"><dt>书号</dt><dd className="mono">{book.data.book_no}</dd><dt>作者</dt><dd>{book.data.authors.join('、')}</dd>
          <dt>出版社</dt><dd>{book.data.publisher}</dd></dl>
        <div className="row"><strong className="price-large">{yuan(book.data.price)}</strong>
          <button className="button primary" onClick={() => {
            if (add(book.data!)) { setAdded(count => count + 1); setLimit(false) }
            else setLimit(true)
          }}><ShoppingBag size={18}/>{added ? '再加入一本' : '加入购物袋'}</button></div>
        <div className="detail-feedback" role="status">{added > 0 && <span>已加入 {added} 册</span>}
          {added > 0 && <button className="button text-button" onClick={openCart}>查看购物袋</button>}</div>
        {limit && <Failure message="已达到单笔订单的数量上限。"/>}
      </div>
      {Boolean(book.data.keywords.length) && <div className="detail-extra row">{book.data.keywords.map(keyword => <button className="button outline tag" key={keyword} onClick={() => search(keyword)}>{keyword}</button>)}</div>}
      {Boolean(book.data.volumes.length) && <section className="detail-extra"><h4>套装分册</h4><ol>{book.data.volumes.map((volume, index) => <li key={index}>{volume}</li>)}</ol></section>}
      {book.data.contents && <details className="detail-extra book-contents"><summary>查看目录</summary><p>{book.data.contents}</p></details>}
    </div>}
  </Modal>
}

export type CartItem = { book: Book; quantity: number }

async function checkoutRequestId(userId: number, address: string, items: { book_id: number; quantity: number }[]) {
  const body = new TextEncoder().encode(JSON.stringify([userId, address, items]))
  const hash = await crypto.subtle.digest('SHA-256', body)
  const key = Array.from(new Uint8Array(hash), byte => byte.toString(16).padStart(2, '0')).join('')
  const stored = sessionStorage.getItem('paper-checkout-request')
  if (stored?.startsWith(key + ':')) return stored.slice(key.length + 1)
  const id = crypto.randomUUID()
  sessionStorage.setItem('paper-checkout-request', key + ':' + id)
  return id
}

export function Cart({ items, change, session, sessionPending, review, close, goReview, back, ordered }: {
  items: CartItem[]; change: (id: number, difference: number) => void; session: Session; sessionPending: boolean; review: boolean
  close: () => void; goReview: () => void; back: () => void; ordered: (id: number, items: CartItem[]) => void
}) {
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const sending = useRef(false)
  const addressField = useRef<HTMLTextAreaElement>(null)
  const [address, setAddress] = useState(session.user?.address || '')
  const [quote, setQuote] = useState<CheckoutQuote>()
  const [quoteError, setQuoteError] = useState('')
  const [attempt, setAttempt] = useState(0)
  const requestItems = useMemo(() => items.map(({book, quantity}) => ({ book_id: book.id, quantity }))
    .sort((a, b) => a.book_id - b.book_id), [items])
  const customerId = session.user?.role === 'customer' ? session.user.id : undefined
  useEffect(() => {
    if (review && customerId) addressField.current?.focus({ preventScroll: true })
  }, [review, customerId])
  useEffect(() => {
    if (!review || !customerId || !requestItems.length) return
    const controller = new AbortController()
    setQuote(undefined)
    setQuoteError('')
    api<CheckoutQuote>('/orders/preview', { method: 'POST', body: JSON.stringify({ items: requestItems }), signal: controller.signal })
      .then(value => { if (!controller.signal.aborted) setQuote(value) })
      .catch(reason => { if (!controller.signal.aborted) setQuoteError((reason as Error).message) })
    return () => controller.abort()
  }, [review, customerId, requestItems, attempt])
  const cost = items.reduce((sum, item) => sum + Math.round(Number(item.book.price) * 100) * item.quantity, 0)
  const discount = review ? quote?.discount_percent : session.discount_percent
  const subtotal = review ? quote?.subtotal : cost / 100
  const total = review ? quote?.total : Math.round(cost * (100 - (discount || 0)) / 100) / 100
  async function purchase(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (sending.current || !customerId || !quote || !address.trim()) return
    sending.current = true
    setBusy(true); setError('')
    try {
      const requestId = await checkoutRequestId(customerId, address.trim(), requestItems)
      const response = await send('/orders', { request_id: requestId, address: address.trim(), items: requestItems, quote_token: quote.token })
      sessionStorage.removeItem('paper-checkout-request')
      ordered(response.id, items)
    } catch (reason) {
      setError((reason as Error).message)
      if (reason instanceof ApiRequestError && reason.status === 409) {
        setQuote(undefined)
        setAttempt(value => value + 1)
      }
    } finally { sending.current = false; setBusy(false) }
  }
  return <Modal title={review ? '确认订单' : '购物袋'} drawer close={close} locked={busy}>
    {!items.length ? <Empty title="购物袋还是空的" icon={<ShoppingBag/>}><button className="button primary" onClick={close}>继续选书</button></Empty> : <>
      <div className="cart-list">{items.map(({ book, quantity }) => {
        const confirmed = review ? quote?.lines.find(line => line.book_id === book.id) : undefined
        const price = review ? confirmed?.price : book.price
        const backorder = review ? confirmed?.backorder || 0 : Math.max(0, quantity - book.stock)
        return <div className="cart-item" key={book.id}>
        <div className={`cart-cover stage-${book.cover_style}`}><Cover book={book}/></div>
        <div className="cart-line"><strong>{confirmed?.title || book.title}</strong>{price && <small>{yuan(price)} / 册</small>}
          {backorder > 0 && <small className="stock-backorder">{backorder} 册需补货</small>}
          {review ? <span>{quantity} 册</span> : <div className="stepper">
            <button className="icon-button" aria-label={`减少《${book.title}》数量`} onClick={() => change(book.id, -1)}><Minus size={16}/></button>
            <output aria-label={`《${book.title}》数量`}>{quantity}</output>
            <button className="icon-button" aria-label={`增加《${book.title}》数量`} disabled={quantity >= 999} onClick={() => change(book.id, 1)}><Plus size={16}/></button>
          </div>}</div>
        <strong className="amount">{price ? yuan(Number(price) * quantity) : '—'}</strong>
      </div>})}</div>
      <dl className="cart-totals"><dt>书款小计</dt><dd>{subtotal === undefined ? '—' : yuan(subtotal)}</dd>
        {Boolean(discount) && subtotal !== undefined && total !== undefined && <><dt>会员优惠 {discount}%</dt><dd>−{yuan(Number(subtotal) - Number(total))}</dd></>}
        <dt>{review ? '订单金额' : '预计应付'}</dt><dd className="price-large">{total === undefined ? '—' : yuan(total)}</dd>
      </dl>
      {review && customerId ? <form className="stack" onSubmit={purchase}>
        {!quote && !quoteError && <Loading label="正在核对价格和库存…"/>}
        <Failure message={quoteError} retry={() => setAttempt(value => value + 1)}/>
        <Field label="收货地址"><textarea ref={addressField} required maxLength={240} value={address} disabled={busy} onChange={e => setAddress(e.target.value)}/></Field>
        <p className="muted">订单发货时按账户余额和信用额度扣款。</p>
        <Failure message={error}/>
        <div className="row checkout-actions"><button type="button" className="button outline" disabled={busy} onClick={() => {
          back(); setQuote(undefined); setError('')
        }}><ArrowLeft size={17}/>返回购物袋</button>
          <button className="button primary" disabled={busy || !quote || !address.trim()}>{busy ? '正在提交…' : '提交订单'}</button></div>
      </form> : <button className="button primary full" disabled={sessionPending} onClick={goReview}>
        {sessionPending ? '正在检查登录状态…' : customerId ? '去结算' : '登录后结算'}<ArrowRight size={18}/>
      </button>}
    </>}
  </Modal>
}

export function Account({ session, path, search, shelfHref, navigate, login, changed, notify, revision, ask }: {
  session: Session; path: string; search: string; shelfHref: string; navigate: (href: string) => void
  login: () => void; changed: (data: Session) => void; notify: (message: string) => void; revision: number; ask: () => void
}) {
  const params = new URLSearchParams(search)
  const tab = params.get('tab') || 'profile'
  const isCustomer = session.user?.role === 'customer'
  const orders = useLoad<Order[]>(isCustomer && path === '/orders' ? '/orders' : null, revision)
  const quotes = useLoad<Quote[]>(isCustomer && path === '/account' && tab === 'quotes' ? '/quotes' : null, revision)
  const ledger = useLoad<Ledger[]>(isCustomer && path === '/account' && tab === 'ledger' ? '/ledger' : null, revision)
  const [edit, setEdit] = useState(false)
  useEffect(() => { setEdit(false) }, [path])
  const user = session.user
  return <main className="content-page" id="main" tabIndex={-1}>
    <div className="page-head"><a className="back-link" href={shelfHref} onClick={event => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
      event.preventDefault(); navigate(shelfHref)
    }}><ChevronLeft size={17}/> 返回书架</a><h1>{path === '/orders' ? '我的订单' : '我的账户'}</h1></div>
    {!isCustomer || !user ? <Empty title="请使用读者账号登录"><button className="button primary" onClick={login}>登录或注册</button></Empty>
    : path === '/orders' ? <>
      <Failure message={orders.error} retry={orders.reload}/>{orders.pending && !orders.data && <Loading/>}
      {orders.data && <OrderList orders={orders.data} highlight={Number(params.get('order'))}/>}
    </> : <>
      <div className="account-summary"><div><span>账户余额</span><strong>{yuan(user.balance)}</strong></div>
        <div><span>信用等级</span><strong>第 {user.credit_level} 级</strong></div>
        <div><span>读者折扣</span><strong>减免 {session.discount_percent}%</strong></div>
        <div><span>透支额度</span><strong>{user.credit_level === 5 ? '无上限' : user.credit_level < 3 ? '不可透支' : yuan(user.credit_limit)}</strong></div></div>
      <div className="switch-row">{[['profile', '账户信息'], ['ledger', '余额明细'], ['quotes', '找书询价']].map(([value, label]) =>
        <button className={tab === value ? 'selected' : ''} aria-pressed={tab === value} onClick={() => navigate(`/account?tab=${value}`)} key={value}>{label}</button>)}</div>
      {tab === 'profile' && <section className="sheet padded"><div className="row justify"><h2>个人资料</h2><button className="button outline" onClick={() => setEdit(true)}>编辑资料</button></div>
        <dl className="definition"><dt>登录账号</dt><dd>{user.username}</dd><dt>姓名</dt><dd>{user.name}</dd><dt>默认收货地址</dt><dd>{user.address}</dd></dl></section>}
      {tab === 'ledger' && <section className="sheet padded"><Failure message={ledger.error} retry={ledger.reload}/>{ledger.pending && !ledger.data && <Loading/>}
        {ledger.data?.length ? <div className="activity-list">{ledger.data.map(line => <div key={line.id}><span>{line.order_id ? '订单扣款' : '书店入账'}<small>{date(line.created_at)}</small></span>
          <span>{Number(line.amount) > 0 ? '+' : '−'}{yuan(Math.abs(Number(line.amount)))}<small>余额 {yuan(line.balance_after)}</small></span></div>)}</div>
          : !ledger.pending && !ledger.error && <Empty title="暂无余额明细"/>}</section>}
      {tab === 'quotes' && <section><div className="section-heading"><h2>询价记录</h2><button className="button primary" onClick={ask}>新建询价</button></div>
        <Failure message={quotes.error} retry={quotes.reload}/>{quotes.pending && !quotes.data && <Loading/>}
        {quotes.data?.length ? <div className="quote-list">{quotes.data.map(quote => <article className="sheet padded" key={quote.id}>
          <div className="row justify"><h2>{quote.query_text}</h2><Pill tone={quote.reply ? 'green' : 'amber'}>{quote.reply ? '已回复' : '待回复'}</Pill></div>
          <small className="muted">{date(quote.created_at)}</small>{quote.note && <p>{quote.note}</p>}
          {quote.reply && <div className="quote-reply"><strong>书店回复</strong><p>{quote.reply}</p>{quote.quoted_price && <strong>{yuan(quote.quoted_price)}</strong>}</div>}
        </article>)}</div> : !quotes.pending && !quotes.error && <Empty title="暂无询价"/>}</section>}
      {edit && <FormDialog title="编辑个人资料" submitLabel="保存资料" close={() => setEdit(false)} onSubmit={async data => {
        changed(await send<Session>('/profile', { name: data.get('name'), address: data.get('address') }))
        setEdit(false); notify('个人资料已更新')
      }}><Field label="姓名"><input name="name" required defaultValue={user.name} maxLength={80}/></Field>
        <Field label="默认收货地址"><textarea name="address" required defaultValue={user.address} maxLength={240}/></Field></FormDialog>}
    </>}
  </main>
}
