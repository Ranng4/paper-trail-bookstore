import { useCallback, useEffect, useState } from 'react'

export type Money = string
export type Book = {
  id: number; book_no: string; title: string; publisher: string; category: string
  price: Money; summary: string; cover_style: string; cover_url: string; stock: number; author_text: string
}
export type BookDetail = Book & {
  contents: string | null; authors: string[]; keywords: string[]; volumes: string[]
  min_stock: number | null; shelf: string | null
}
export type Catalog = {
  books: Book[]; total: number; featured: Book | null; page: number
  categories: { category: string; count: number }[]
}
export type User = {
  id: number; username: string; name: string; role: 'customer' | 'staff' | 'supplier'
  address: string; balance: Money; credit_level: number; credit_limit: Money
}
export type Session = { user: User | null; discount_percent: number | null }
export type CheckoutQuote = {
  token: string; discount_percent: number; subtotal: Money; total: Money
  lines: { book_id: number; title: string; price: Money; quantity: number; backorder: number }[]
}
export type Order = {
  id: number; customer_id: number; customer_name: string; address: string
  discount_percent: number; subtotal: Money; total: Money
  status: 'pending' | 'shipped'; fulfillment: 'ready' | 'backorder' | 'shipped'
  created_at: string; shipped_at: string | null; carrier: string | null; tracking_no: string | null
  items: { book_id: number; book_title: string; quantity: number; unit_price: Money }[]
}
export type Quote = {
  id: number; customer_name: string; query_text: string; note: string; reply: string | null
  quoted_price: Money | null; created_at: string; replied_at: string | null
}
export type Ledger = { id: number; order_id: number | null; amount: Money; balance_after: Money; created_at: string }
export type StockBook = Book & { min_stock: number; shelf: string }
export type Movement = { id: number; quantity_delta: number; stock_after: number; created_at: string }
export type Shortage = {
  book_id: number; book_no: string; title: string; publisher: string
  stock: number; min_stock: number; supplier_id: number | null; preferred_supplier_id: number | null
  quantity: number; manual_quantity: number; pending_quantity: number; incoming_quantity: number; registered_at: string | null
}
export type Purchase = {
  id: number; book_id: number; title: string; book_no: string; supplier_name: string
  quantity: number; unit_cost: Money; status: 'ordered' | 'received'; created_at: string; received_at: string | null
}
export type Supplier = { id: number; username: string; name: string; contact: string; email: string; phone: string }
export type Offer = {
  supplier_id: number; supplier_name: string; book_id: number | null; book_no: string
  title: string; publisher: string; cost: Money; available: number; updated_at: string
}

export class ApiRequestError extends Error {
  constructor(readonly status: number, message: string) { super(message) }
}

export async function api<T>(path: string, options: RequestInit = {}): Promise<T> {
  try {
    const response = await fetch(`/api${path}`, {
      credentials: 'same-origin',
      cache: 'no-store',
      ...options,
      headers: { Accept: 'application/json', ...options.headers, ...(options.body ? { 'Content-Type': 'application/json' } : {}) },
    })
    if (response.headers.get('content-type')?.includes('application/json')) {
      const data = await response.json()
      if (response.ok) return data as T
      if (response.status === 401 && path !== '/login') window.dispatchEvent(new Event('paper:session-expired'))
      throw new ApiRequestError(response.status, data.message || '提交失败，请核对填写内容。')
    }
    throw new ApiRequestError(response.status, response.status === 422 ? '请核对表单内容后重试。' : '服务暂时不可用，请稍后重试。')
  } catch (error) {
    if (error instanceof TypeError) throw new Error('无法连接书店服务，请检查网络后重试。')
    throw error
  }
}

export function send<T = { id: number }>(path: string, data: unknown = {}, method = 'POST') {
  return api<T>(path, { method, body: JSON.stringify(data) })
}

export function useLoad<T>(path: string | null, revision = 0) {
  const [state, setState] = useState<{ path: string; data?: T; error: string; pending: boolean }>()
  const [attempt, setAttempt] = useState(0)
  useEffect(() => {
    if (!path) return
    const controller = new AbortController()
    setState(prior => ({ path, data: prior?.path === path ? prior.data : undefined, pending: true, error: '' }))
    api<T>(path, { signal: controller.signal })
      .then(data => { if (!controller.signal.aborted) setState({ path, data, pending: false, error: '' }) })
      .catch(reason => {
        if (!controller.signal.aborted) setState(prior => ({
          path, data: prior?.path === path ? prior.data : undefined, pending: false, error: reason.message,
        }))
      })
    return () => controller.abort()
  }, [path, revision, attempt])
  const current = state?.path === path ? state : undefined
  return { data: current?.data, pending: current?.pending ?? Boolean(path), error: current?.error ?? '',
    reload: useCallback(() => setAttempt(attempt => attempt + 1), []) }
}

export const yuan = (value: Money | number) => `¥${Number(value).toFixed(2)}`
const localTime = new Intl.DateTimeFormat('sv-SE', {
  timeZone: 'Asia/Shanghai', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
})
export const date = (value: string | null) => value ? localTime.format(new Date(value.replace(' ', 'T') + 'Z')) : '—'
export const orderNumber = (id: number) => `DD-${String(id).padStart(5, '0')}`
export const purchaseNumber = (id: number) => `CG-${String(id).padStart(5, '0')}`
export const fulfillmentLabels = { ready: '待发货', backorder: '待补货', shipped: '已发货' } as const
