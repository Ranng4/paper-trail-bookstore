import { createRoot } from 'react-dom/client'
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type MouseEvent, type ReactNode } from 'react'
import { BookOpen, DoorOpen, Moon, ShoppingBag, Sun, UserRound } from 'lucide-react'
import { api, orderNumber, send, useLoad, type Book, type Session, type User } from './api'
import { Account, BookModal, Cart, Store, type CartItem } from './shop'
import { Desk, SupplierPortal } from './desk'
import { Empty, Failure, Field, FormDialog, Loading, Toast } from './ui'
import './styles.css'

const guest: Session = { user: null, discount_percent: null }
const locationKey = () => location.pathname.replace(/\/$/, '') + location.search || '/'
const normalizeHref = (value: string) => value.startsWith('?') ? '/' + value : value
const rolePage = { customer: '/account', staff: '/desk', supplier: '/supplier' }
const roleLabel = { customer: '读者', staff: '员工', supplier: '供应商' }
type Panel =
  | { kind: 'book'; id: number }
  | { kind: 'cart'; review: boolean }
  | { kind: 'quote'; query: string }
  | { kind: 'auth'; mode: 'login' | 'register'; role?: User['role']; resume?: { kind: 'checkout' } | { kind: 'quote'; query: string } }

function readCart(): CartItem[] {
  try {
    const stored: unknown = JSON.parse(localStorage.getItem('paper-cart') || '[]')
    if (!Array.isArray(stored)) return []
    const valid = new Map<number, CartItem>()
    for (const item of stored) {
      if (Number.isSafeInteger(item?.book?.id) && typeof item.book.title === 'string'
        && typeof item.book.price === 'string' && Number.isInteger(item.quantity) && item.quantity > 0) {
        valid.set(item.book.id, { book: item.book, quantity: Math.min(item.quantity, 999) })
      }
    }
    return [...valid.values()].slice(0, 30)
  } catch { return [] }
}

function App() {
  const [href, setHref] = useState(() => normalizeHref(locationKey()))
  const path = href.split('?')[0]
  const [shelfHref, setShelfHref] = useState<string>(() => path === '/' ? href : '/')
  const [visitedShelf, setVisitedShelf] = useState(path === '/')
  const [panel, setPanel] = useState<Panel>()
  const [session, setSession] = useState<Session | null>(null)
  const sessionLoad = useLoad<Session>('/session')
  const authChanged = useRef(false)
  const [dark, setDark] = useState(() => {
    const saved = localStorage.getItem('paper-theme')
    return saved ? saved === 'dark' : matchMedia('(prefers-color-scheme: dark)').matches
  })
  const [cart, setCart] = useState<CartItem[]>(readCart)
  const currentCart = useRef(cart)
  const [toast, setToast] = useState('')
  const [revision, setRevision] = useState(0)
  const [loggingOut, setLoggingOut] = useState(false)
  const [logoutError, setLogoutError] = useState('')
  const scrollPositions = useRef(new Map<string, number>())
  const scrollTarget = useRef<number | undefined>(undefined)
  const focusPage = useRef(false)
  const currentHref = useRef(href)
  const clearToast = useCallback(() => setToast(''), [])
  const closePanel = () => setPanel(undefined)

  const applyLocation = useCallback((next: string) => {
    currentHref.current = next
    setHref(next)
    if (next.split('?')[0] === '/') {
      setVisitedShelf(true)
      setShelfHref(next)
    }
  }, [])
  useEffect(() => {
    const restoration = history.scrollRestoration
    history.scrollRestoration = 'manual'
    const back = () => {
      scrollPositions.current.set(currentHref.current, window.scrollY)
      const next = normalizeHref(locationKey())
      scrollTarget.current = scrollPositions.current.get(next) ?? 0
      applyLocation(next)
      setPanel(undefined)
    }
    window.addEventListener('popstate', back)
    return () => {
      window.removeEventListener('popstate', back)
      history.scrollRestoration = restoration
    }
  }, [applyLocation])
  useLayoutEffect(() => {
    if (scrollTarget.current !== undefined) {
      window.scrollTo({ top: scrollTarget.current })
      scrollTarget.current = undefined
    }
    if (focusPage.current) {
      document.getElementById('main')?.focus({ preventScroll: true })
      focusPage.current = false
    }
  }, [href])
  useEffect(() => {
    if (!authChanged.current && sessionLoad.data) setSession(sessionLoad.data)
  }, [sessionLoad.data])
  useEffect(() => {
    const expire = () => {
      authChanged.current = true
      setSession(guest)
    }
    window.addEventListener('paper:session-expired', expire)
    return () => window.removeEventListener('paper:session-expired', expire)
  }, [])
  const userId = session?.user?.id
  useEffect(() => {
    if (path !== '/account' || !userId) return
    const controller = new AbortController()
    api<Session>('/session', { signal: controller.signal }).then(updated => {
      if (!controller.signal.aborted) setSession(current => current?.user?.id === userId ? updated : current)
    }).catch(() => {})
    return () => controller.abort()
  }, [path, userId])
  useEffect(() => {
    document.documentElement.dataset.theme = dark ? 'dark' : 'light'
    localStorage.setItem('paper-theme', dark ? 'dark' : 'light')
  }, [dark])
  useEffect(() => { localStorage.setItem('paper-cart', JSON.stringify(cart)) }, [cart])

  function navigate(next: string, preserveScroll = false) {
    if (next === currentHref.current) return
    scrollPositions.current.set(currentHref.current, window.scrollY)
    scrollTarget.current = preserveScroll ? window.scrollY : (next === shelfHref && path !== '/' ? scrollPositions.current.get(next) ?? 0 : 0)
    focusPage.current = next.split('?')[0] !== path
    history.pushState(null, '', next)
    applyLocation(next)
    closePanel()
  }
  function link(event: MouseEvent<HTMLAnchorElement>, next: string) {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) return
    event.preventDefault()
    navigate(next)
  }
  function updateCart(items: CartItem[]) {
    currentCart.current = items
    setCart(items)
  }
  function add(book: Book) {
    const items = currentCart.current
    const existing = items.find(item => item.book.id === book.id)
    if ((!existing && items.length >= 30) || (existing && existing.quantity >= 999)) {
      if (panel?.kind !== 'book') setToast('已达到单笔订单的数量上限')
      return false
    }
    updateCart(existing ? items.map(item => item.book.id === book.id ? { book, quantity: item.quantity + 1 } : item) : [...items, { book, quantity: 1 }])
    if (panel?.kind !== 'book') setToast(`《${book.title}》已加入购物袋`)
    return true
  }
  async function logout() {
    setLoggingOut(true); setLogoutError('')
    try {
      await send('/logout')
      authChanged.current = true
      setSession(guest); closePanel(); setToast('已退出登录')
    } catch (reason) { setLogoutError((reason as Error).message) }
    finally { setLoggingOut(false) }
  }
  const activeSession = session || guest
  const user = activeSession.user
  const workspace = path === '/desk' || path.startsWith('/desk/') || path === '/supplier'
  const requires = path === '/supplier' ? 'supplier' : 'staff'
  const accountPage = path === '/account' || path === '/orders'
  const count = cart.reduce((sum, item) => sum + item.quantity, 0)
  const navLink = (next: string, label: ReactNode, selected: boolean) => <a href={next}
    aria-current={selected ? 'page' : undefined} className={selected ? 'current' : ''} onClick={event => link(event, next)}>{label}</a>
  function login(role?: User['role'], resume?: Extract<Panel, { kind: 'auth' }>['resume']) {
    setPanel({ kind: 'auth', mode: 'login', role, resume })
  }
  function ask(query: string) {
    if (user?.role === 'customer') setPanel({ kind: 'quote', query })
    else login('customer', { kind: 'quote', query })
  }
  function ordered(id: number, submitted: CartItem[]) {
    const quantities = new Map(submitted.map(item => [item.book.id, item.quantity]))
    updateCart(currentCart.current.map(item => ({ ...item, quantity: item.quantity - (quantities.get(item.book.id) || 0) }))
      .filter(item => item.quantity > 0))
    setRevision(value => value + 1)
    navigate(`/orders?order=${id}`)
    setToast(`订单 ${orderNumber(id)} 已提交`)
  }

  return <>
    <a className="skip-link" href="#main">跳到主要内容</a>
    <header className="global">
      <a className="brand" href={shelfHref} onClick={event => link(event, shelfHref)} aria-label="纸间书店首页">
        <span className="brand-icon"><BookOpen size={22} strokeWidth={1.6}/></span>
        <strong>纸间书店</strong>
      </a>
      <nav className="top-nav" aria-label="主要导航">
        {navLink(shelfHref, '书架', path === '/')}
        {(!user || user.role === 'customer') && navLink('/orders', '我的订单', path === '/orders')}
        {(!user || user.role === 'staff' || path.startsWith('/desk')) && navLink('/desk', '员工工作台', path.startsWith('/desk'))}
        {(user?.role === 'supplier' || path === '/supplier') && navLink('/supplier', '供货目录', path === '/supplier')}
      </nav>
      <div className="header-actions">
        <button className="icon-button theme-switch" aria-label={dark ? '切换为浅色' : '切换为深色'} title={dark ? '浅色主题' : '深色主题'} onClick={() => setDark(value => !value)}>
          {dark ? <Sun size={19}/> : <Moon size={19}/>}
        </button>
        {user?.role === 'customer' && <a className="button user-button" href="/account" aria-label="我的账户" onClick={event => link(event, '/account')}><UserRound size={18}/><span>{user.name}</span></a>}
        {user ? <button className="icon-button" title="退出登录" aria-label="退出登录" onClick={() => void logout()} disabled={loggingOut}><DoorOpen size={19}/></button>
          : <button className="button user-button" onClick={() => login(workspace ? requires : accountPage ? 'customer' : undefined)} aria-label="登录"><UserRound size={18}/><span>登录</span></button>}
        {!workspace && <button className="button bag-button" aria-label={`购物袋，${count} 册`} onClick={() => setPanel({ kind: 'cart', review: false })}>
          <ShoppingBag size={19}/><span>购物袋</span><b>{count > 99 ? '99+' : count}</b>
        </button>}
      </div>
    </header>
    <Failure message={logoutError}/>
    {visitedShelf && <div hidden={path !== '/'}><Store active={path === '/'} href={shelfHref} add={add}
      open={id => setPanel({ kind: 'book', id })} ask={ask} navigate={navigate} revision={revision}/></div>}
    {workspace && (sessionLoad.pending && !session ? <main className="content-page" id="main" tabIndex={-1}><Loading label="正在读取登录状态…"/></main>
      : user?.role === requires ? (requires === 'staff'
        ? <Desk key={user.id} user={user} path={path} search={href.split('?')[1] || ''} navigate={navigate} notify={setToast}/>
        : <SupplierPortal key={user.id} user={user} notify={setToast}/>)
      : <main className="content-page" id="main" tabIndex={-1}><Failure message={sessionLoad.error} retry={sessionLoad.reload}/>
        <div className="page-head"><h1>{requires === 'staff' ? '员工工作台' : '供货目录'}</h1></div>
        <Empty title={`请使用${roleLabel[requires]}账号登录`}>
          <div className="row">
            {user && <a className="button outline" href={rolePage[user.role]} onClick={event => link(event, rolePage[user.role])}>返回我的页面</a>}
            <button className="button primary" onClick={() => login(requires)}>{user ? '切换账号' : `${roleLabel[requires]}登录`}</button>
          </div>
        </Empty></main>)}
    {accountPage && (sessionLoad.pending && !session
      ? <main className="content-page" id="main" tabIndex={-1}><Loading label="正在读取登录状态…"/></main>
      : <Account key={user?.id || 'guest'} session={activeSession} path={path} search={href.split('?')[1] || ''} shelfHref={shelfHref} navigate={navigate}
        login={() => login('customer')} changed={setSession} notify={setToast} ask={() => ask('')} revision={revision}/>)}
    {path !== '/' && !workspace && !accountPage && <main className="content-page" id="main" tabIndex={-1}>
      <Empty title="找不到这个页面"><a className="button primary" href={shelfHref} onClick={event => link(event, shelfHref)}>返回书架</a></Empty>
    </main>}
    <footer className="footer"><span>纸间书店</span><div className="row">
      {!path.startsWith('/desk') && user?.role === 'customer' && <a href="/desk" onClick={event => link(event, '/desk')}>员工入口</a>}
      <a href="/supplier" onClick={event => link(event, '/supplier')}>供应商入口</a>
    </div></footer>
    {panel?.kind === 'book' && <BookModal key={panel.id} id={panel.id} close={closePanel} add={add}
      openCart={() => setPanel({ kind: 'cart', review: false })}
      search={keyword => { closePanel(); navigate(`/?q=${encodeURIComponent(keyword)}&field=keyword`, true) }}/>}
    {panel?.kind === 'cart' && <Cart items={cart} session={activeSession} sessionPending={!session && sessionLoad.pending}
      review={panel.review} change={(id, difference) => updateCart(currentCart.current
      .map(item => item.book.id === id ? { ...item, quantity: Math.min(999, item.quantity + difference) } : item).filter(item => item.quantity > 0))}
      close={closePanel} goReview={() => user?.role === 'customer' ? setPanel({ kind: 'cart', review: true }) : login('customer', { kind: 'checkout' })}
      back={() => setPanel({ kind: 'cart', review: false })} ordered={ordered}/>}
    {panel?.kind === 'quote' && user?.role === 'customer' && <FormDialog title="找书询价" submitLabel="发送询价" close={closePanel} onSubmit={async data => {
      await send('/quotes', { query_text: data.get('query_text'), note: data.get('note') })
      closePanel(); setRevision(value => value + 1); navigate('/account?tab=quotes'); setToast('询价已发送')
    }}>
      <Field label="书名、作者或书号"><input name="query_text" defaultValue={panel.query} maxLength={160} required/></Field>
      <Field label="补充说明"><textarea name="note" maxLength={400}/></Field>
    </FormDialog>}
    {panel?.kind === 'auth' && <FormDialog key={panel.mode} title={panel.mode === 'register' ? '注册读者账号' : panel.role ? `${roleLabel[panel.role]}登录` : '登录纸间书店'}
      submitLabel={panel.mode === 'register' ? '注册并登录' : '登录'} cancelLabel={panel.resume?.kind === 'checkout' ? '返回购物袋' : '取消'}
      close={() => panel.resume?.kind === 'checkout' ? setPanel({ kind: 'cart', review: false }) : closePanel()} onSubmit={async data => {
        const account = await send<Session>(panel.mode === 'register' ? '/register' : '/login',
          { ...Object.fromEntries(data.entries()), expected_role: panel.role })
        authChanged.current = true
        setSession(account)
        if (panel.resume?.kind === 'checkout') { setPanel({ kind: 'cart', review: true }); return }
        if (panel.resume?.kind === 'quote') { setPanel(panel.resume); return }
        closePanel(); setToast(`欢迎，${account.user?.name || '读者'}`)
        const nextRole = account.user?.role
        if (nextRole === 'staff' && !path.startsWith('/desk')) navigate('/desk')
        if (nextRole === 'supplier' && path !== '/supplier') navigate('/supplier')
      }}>
      {panel.resume && <p className="muted">{panel.resume.kind === 'checkout' ? '登录后会直接进入订单确认。' : '登录后继续填写询价。'}</p>}
      <Field label="账号"><input name="username" autoComplete="username" required maxLength={32} autoCapitalize="none"/></Field>
      <Field label="密码"><input name="password" type="password" autoComplete={panel.mode === 'register' ? 'new-password' : 'current-password'} minLength={panel.mode === 'register' ? 8 : 1} maxLength={128} required/></Field>
      {panel.mode === 'register' ? <>
        <Field label="姓名"><input name="name" autoComplete="name" required maxLength={80}/></Field>
        <Field label="默认收货地址"><textarea name="address" autoComplete="street-address" required maxLength={240}/></Field>
        <button type="button" className="button text-button" onClick={() => setPanel({ ...panel, mode: 'login' })}>已有账号？返回登录</button>
      </> : (!panel.role || panel.role === 'customer') && <button type="button" className="button text-button"
        onClick={() => setPanel({ ...panel, role: 'customer', mode: 'register' })}>注册读者账号</button>}
    </FormDialog>}
    <Toast message={toast} clear={clearToast}/>
  </>
}

createRoot(document.getElementById('root')!).render(<App/>)
