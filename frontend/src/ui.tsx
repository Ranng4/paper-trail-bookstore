import { useEffect, useId, useLayoutEffect, useRef, useState, type FormEvent, type ReactNode } from 'react'
import { AlertCircle, BookOpen, Check, ChevronDown, LoaderCircle, X } from 'lucide-react'
import { date, fulfillmentLabels, orderNumber, yuan, type Book, type Order } from './api'

export function Cover({ book, className = '' }: { book: Pick<Book, 'title' | 'cover_style' | 'author_text' | 'category' | 'cover_url'>; className?: string }) {
  // 有真实封面就显示图片；新加的书没有图，退回原来按分类配色的样式封面
  if (book.cover_url) {
    return <div className={`cover cover-photo ${className}`}>
      <img src={book.cover_url} alt={`《${book.title}》封面`} loading="lazy" />
    </div>
  }
  return <div className={`cover cover-${book.cover_style} ${className}`} aria-hidden="true">
    <span className="cover-edition">{book.category}文库</span>
    <span className="cover-title">{book.title}</span>
    <span className="cover-motif"><i /><i /><i /></span>
    <span className="cover-author">{book.author_text.replaceAll('／', ' · ')}</span>
  </div>
}

export function Empty({ title, children, icon = <BookOpen /> }: { title: string; children?: ReactNode; icon?: ReactNode }) {
  return <div className="empty"><span className="empty-icon" aria-hidden="true">{icon}</span><h3>{title}</h3>{children}</div>
}

export function Loading({ label = '正在读取…' }: { label?: string }) {
  return <div className="loading" role="status"><LoaderCircle className="spin" size={19} />{label}</div>
}

export function Failure({ message, retry }: { message: string; retry?: () => void }) {
  if (!message) return null
  return <div className="failure" role="alert"><AlertCircle size={18} /><span>{message}</span>{retry && <button className="button outline" onClick={retry}>重试</button>}</div>
}

export function Modal({ title, children, close, drawer = false, locked = false, wide = false }: {
  title: string; children: ReactNode; close: () => void; drawer?: boolean; locked?: boolean; wide?: boolean
}) {
  const ref = useRef<HTMLDialogElement>(null)
  const titleId = useId()
  useLayoutEffect(() => {
    const dialog = ref.current
    if (!dialog) return
    const trigger = document.activeElement instanceof HTMLElement ? document.activeElement : null
    dialog.showModal()
    const initial = dialog.querySelector<HTMLElement>('input:not([type="hidden"]), select, textarea') || dialog.querySelector<HTMLElement>('h2')
    initial?.focus({ preventScroll: true })
    return () => {
      dialog.close()
      queueMicrotask(() => {
        if (trigger?.isConnected && !document.querySelector('dialog[open]') && document.activeElement === document.body) {
          trigger.focus({ preventScroll: true })
        }
      })
    }
  }, [])
  return <dialog ref={ref} className={`modal ${drawer ? 'drawer' : ''} ${wide ? 'wide' : ''}`}
    aria-labelledby={titleId} aria-busy={locked} onCancel={event => { event.preventDefault(); if (!locked) close() }}
    onClick={event => {
      if (locked || event.target !== event.currentTarget) return
      const rect = event.currentTarget.getBoundingClientRect()
      if (event.clientX < rect.left || event.clientX > rect.right || event.clientY < rect.top || event.clientY > rect.bottom) close()
    }}>
    <div className="modal-head"><h2 id={titleId} tabIndex={-1}>{title}</h2><button className="icon-button" title="关闭" aria-label="关闭" disabled={locked} onClick={close}><X size={21} /></button></div>
    <div className="modal-body">{children}</div>
  </dialog>
}

export function FormDialog({ title, submitLabel, onSubmit, close, children, wide = false, cancelLabel = '取消' }: {
  title: string; submitLabel: string; onSubmit: (data: FormData) => Promise<unknown>
  close: () => void; children: ReactNode; wide?: boolean; cancelLabel?: string
}) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const sending = useRef(false)
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (sending.current) return
    sending.current = true
    setBusy(true)
    setError('')
    try { await onSubmit(new FormData(event.currentTarget)) }
    catch (reason) { setError((reason as Error).message) }
    finally { sending.current = false; setBusy(false) }
  }
  return <Modal title={title} close={close} locked={busy} wide={wide}>
    <form className="stack" onSubmit={submit}>
      <fieldset disabled={busy} className="form-fields">{children}</fieldset>
      <Failure message={error} />
      <div className="modal-actions"><button className="button outline" type="button" onClick={close} disabled={busy}>{cancelLabel}</button>
        <button className="button primary" disabled={busy}>{busy ? '正在提交…' : submitLabel}</button></div>
    </form>
  </Modal>
}

export function Field({ label, children }: { label: string; children: ReactNode }) {
  return <label className="field"><span>{label}</span>{children}</label>
}

export function Pill({ children, tone = 'neutral' }: { children: ReactNode; tone?: 'neutral' | 'green' | 'amber' | 'red' }) {
  return <span className={`pill ${tone}`}>{children}</span>
}

export function OrderList({ orders, staff = false, ship, restock, highlight = 0, empty = '暂无订单' }: {
  orders: Order[]; staff?: boolean; ship?: (order: Order) => void; restock?: (order: Order) => void; highlight?: number; empty?: string
}) {
  if (!orders.length) return <Empty title={empty} />
  return <div className="order-list">{orders.map(order => <details className="order-entry" key={order.id} open={order.id === highlight ? true : undefined}>
    <summary><span><strong className="mono">{orderNumber(order.id)}</strong>
      <small>{staff ? `${order.customer_name} · ` : ''}{date(order.created_at)} · {order.items.reduce((sum, item) => sum + item.quantity, 0)} 册</small></span>
      <Pill tone={order.fulfillment === 'shipped' ? 'green' : order.fulfillment === 'backorder' ? 'red' : 'amber'}>{fulfillmentLabels[order.fulfillment]}</Pill>
      <strong className="order-total">{yuan(order.total)}</strong><ChevronDown className="order-chevron" size={18} /></summary>
    <div className="order-detail">
      <dl className="definition"><dt>收货地址</dt><dd>{order.address}</dd><dt>会员折扣</dt><dd>减免 {order.discount_percent}%</dd>
        {order.shipped_at && <><dt>发货时间</dt><dd>{date(order.shipped_at)}</dd><dt>物流信息</dt><dd>{order.carrier} · {order.tracking_no}</dd></>}</dl>
      <div className="line-items">{order.items.map(item => <div key={item.book_id}>
        <span>{item.book_title}</span><span>{yuan(item.unit_price)} × {item.quantity}</span>
      </div>)}</div>
      {staff && order.fulfillment === 'ready' && ship && <button className="button primary" onClick={() => ship(order)}>登记发货</button>}
      {staff && order.fulfillment === 'backorder' && restock && <div className="row">
        <span className="muted">库存齐备后可登记发货。</span><button className="button outline" onClick={() => restock(order)}>查看补货需求</button>
      </div>}
    </div>
  </details>)}</div>
}

export function Toast({ message, clear }: { message: string; clear: () => void }) {
  useEffect(() => {
    if (!message) return
    const timer = window.setTimeout(clear, 3800)
    return () => window.clearTimeout(timer)
  }, [message, clear])
  return message ? <div className="toast" role="status"><Check size={19} />{message}<button className="icon-button" onClick={clear} aria-label="关闭消息"><X size={17} /></button></div> : null
}
