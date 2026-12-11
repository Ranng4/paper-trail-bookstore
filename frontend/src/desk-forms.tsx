import { useState } from 'react'
import { date, send, useLoad, yuan, type BookDetail, type Movement, type Offer, type Order, type Shortage, type StockBook, type Supplier, type User } from './api'
import { Empty, Failure, Field, FormDialog, Loading, Modal } from './ui'

type Actions = { close: () => void; done: (message: string) => void }
const lines = (data: FormData, key: string) => String(data.get(key) || '').split(/\r?\n/).map(line => line.trim()).filter(Boolean)
const values = (data: FormData) => Object.fromEntries(data.entries())

export function BookEditor({ id, close, done }: Actions & { id?: number }) {
  const load = useLoad<BookDetail>(id ? `/books/${id}` : null)
  const book = load.data
  if (id && !book) return <Modal title="编辑书目" close={close}><Failure message={load.error} retry={load.reload}/>{!load.error && <Loading/>}</Modal>
  return <FormDialog title={id ? '编辑书目' : '新书入册'} submitLabel={id ? '保存书目' : '入册'} close={close} wide onSubmit={async data => {
    await send(id ? `/books/${id}` : '/books', { ...values(data), initial_stock: Number(data.get('initial_stock')),
      min_stock: Number(data.get('min_stock')), authors: lines(data, 'authors'), keywords: lines(data, 'keywords'), volumes: lines(data, 'volumes') },
      id ? 'PUT' : 'POST')
    done(id ? '书目已更新' : '新书已入册')
  }}>
    <div className="form-grid">
      <Field label="书号"><input name="book_no" required readOnly={Boolean(id)} maxLength={32} defaultValue={book?.book_no}/></Field>
      <Field label="书名"><input name="title" required maxLength={120} defaultValue={book?.title}/></Field>
      <Field label="出版社"><input name="publisher" required maxLength={100} defaultValue={book?.publisher}/></Field>
      <Field label="分类"><input name="category" required maxLength={40} defaultValue={book?.category} list="book-categories"/>
        <datalist id="book-categories">{['数据库','系统','网络','算法','编程','编译','软件工程','分布式'].map(value => <option key={value} value={value}/>)}</datalist></Field>
      <Field label="标价（元）"><input type="number" name="price" required step="0.01" min="0.01" max="999999.99" defaultValue={book?.price}/></Field>
      <Field label="架位"><input name="shelf" maxLength={40} defaultValue={book?.shelf || ''}/></Field>
      {!id && <Field label="初始库存"><input type="number" name="initial_stock" min="0" max="100000" required defaultValue="0"/></Field>}
      <Field label="最低库存"><input type="number" name="min_stock" min="0" max="100000" required defaultValue={book?.min_stock ?? 0}/></Field>
      <Field label="封面样式"><select name="cover_style" defaultValue={book?.cover_style || 'ink'}>
        {[['ink','墨绿'],['fern','杉绿'],['ochre','赭黄'],['brick','砖红'],['plum','梅褐'],['blue','灰蓝'],['sand','沙白'],['slate','岩灰']].map(([value,label]) =>
          <option key={value} value={value}>{label}</option>)}</select></Field>
      <Field label="作者（每行一位，按顺序，最多 4 位）"><textarea name="authors" required maxLength={330} defaultValue={book?.authors.join('\n')}/></Field>
      <Field label="关键词（每行一个，最多 10 个）"><textarea name="keywords" maxLength={420} defaultValue={book?.keywords.join('\n')}/></Field>
      <Field label="分册（每行一册）"><textarea name="volumes" maxLength={6000} defaultValue={book?.volumes.join('\n')}/></Field>
      <Field label="目录"><textarea name="contents" maxLength={6000} defaultValue={book?.contents || ''}/></Field>
    </div>
    <Field label="内容简介"><textarea name="summary" maxLength={800} defaultValue={book?.summary}/></Field>
  </FormDialog>
}

export function StockEditor({ book, close, done }: Actions & { book: StockBook }) {
  const log = useLoad<Movement[]>(`/staff/inventory/${book.id}`)
  return <FormDialog title={`库存调整 · ${book.title}`} submitLabel="登记变动" close={close} onSubmit={async data => {
    await send(`/staff/inventory/${book.id}`, { delta: Number(data.get('delta')) }); done('库存已更新')
  }}>
    <p className="muted">当前库存 {book.stock} 册 · 最低库存 {book.min_stock} 册</p>
    <Field label="库存变动（正数入库、负数出库）"><input name="delta" type="number" min={Math.max(-book.stock, -100000)} max="100000" required/></Field>
    <h3>最近库存流水</h3><Failure message={log.error} retry={log.reload}/>{log.pending && <Loading/>}
    {log.data?.length ? <div className="activity-list">{log.data.slice(0, 10).map(line => <div key={line.id}>
      <span>{date(line.created_at)}</span><span>{line.quantity_delta > 0 ? '+' : ''}{line.quantity_delta} 册 <small>结存 {line.stock_after} 册</small></span>
    </div>)}</div> : !log.pending && !log.error && <p className="muted">暂无库存流水</p>}
  </FormDialog>
}

export function ShortageEditor({ books, suppliers, close, done }: Actions & { books: StockBook[]; suppliers: Supplier[] }) {
  return <FormDialog title="登记缺书" submitLabel="保存登记" close={close} onSubmit={async data => {
    await send('/staff/shortages', { book_id: Number(data.get('book')), supplier_id: Number(data.get('supplier')) || null, quantity: Number(data.get('quantity')) })
    done('缺书登记已保存')
  }}>
    <Field label="书目"><select name="book" required defaultValue=""><option value="" disabled>选择书目</option>{books.map(book =>
      <option value={book.id} key={book.id}>{book.title}（{book.book_no}）</option>)}</select></Field>
    <Field label="期望供应商"><select name="supplier"><option value="">暂无指定供应商</option>{suppliers.map(supplier => <option value={supplier.id} key={supplier.id}>{supplier.name}</option>)}</select></Field>
    <Field label="缺书数量"><input name="quantity" type="number" min="1" max="100000" required/></Field>
    <p className="muted">同一书目的再次登记会更新现有记录。</p>
  </FormDialog>
}

export function PurchaseEditor({ shortage, offers, close, done }: Actions & { shortage: Shortage; offers: Offer[] }) {
  const eligible = offers.filter(offer => offer.book_id === shortage.book_id && offer.available > 0)
  const first = eligible.find(offer => offer.supplier_id === (shortage.preferred_supplier_id || shortage.supplier_id)) || eligible[0]
  const [supplier, setSupplier] = useState(first?.supplier_id || 0)
  const [quantity, setQuantity] = useState(Math.min(first?.available ?? 1, Math.max(1, shortage.quantity - shortage.incoming_quantity)))
  const selected = eligible.find(offer => offer.supplier_id === supplier)
  if (!selected) return <Modal title="生成采购单" close={close}><Empty title="暂无可供货的供应商报价"><p>可请供应商发布这本书的供货信息。</p></Empty></Modal>
  return <FormDialog title={`采购 · ${shortage.title}`} submitLabel="创建采购单" close={close} onSubmit={async () => {
    await send('/staff/purchases', { book_id: shortage.book_id, supplier_id: supplier, quantity }); done('采购单已创建')
  }}>
    <Field label="供应商报价"><select value={supplier} onChange={event => {
      const next = Number(event.target.value); setSupplier(next)
      setQuantity(Math.min(quantity, eligible.find(offer => offer.supplier_id === next)!.available))
    }}>{eligible.map(offer => <option key={offer.supplier_id} value={offer.supplier_id}>{offer.supplier_name} · {yuan(offer.cost)} / 册</option>)}</select></Field>
    <Field label={`采购数量（可供 ${selected.available} 册）`}><input type="number" min="1" max={selected.available} value={quantity || ''} onChange={event => setQuantity(Number(event.target.value))} required/></Field>
    <p className="muted">当前缺书 {shortage.quantity} 册，在途 {shortage.incoming_quantity} 册。采购金额 {yuan(Number(selected.cost) * quantity)}。</p>
  </FormDialog>
}

export function ShipEditor({ order, close, done }: Actions & { order: Order }) {
  return <FormDialog title={`发货 · ${order.customer_name}`} submitLabel="确认扣款并发货" close={close} onSubmit={async data => {
    await send(`/staff/orders/${order.id}/ship`, values(data)); done('库存和余额已扣减，订单已发货')
  }}>
    <p>应扣 {yuan(order.total)} · {order.address}</p>
    <Field label="承运商"><input name="carrier" list="carriers" required maxLength={80}/><datalist id="carriers"><option>顺丰速运</option><option>中国邮政</option><option>中通快递</option></datalist></Field>
    <Field label="运单号"><input name="tracking_no" required maxLength={100}/></Field>
  </FormDialog>
}

export function CustomerEditor({ user, mode, close, done }: Actions & { user: User; mode: 'deposit' | 'credit' }) {
  const [level, setLevel] = useState(user.credit_level)
  const limited = level === 3 || level === 4
  return <FormDialog title={`${mode === 'deposit' ? '余额入账' : '调整信用'} · ${user.name}`}
    submitLabel={mode === 'deposit' ? '确认入账' : '保存信用'} close={close} onSubmit={async data => {
      await send(`/staff/customers/${user.id}/${mode}`, mode === 'deposit' ? values(data) : { level, limit: data.get('limit') || '0' }, mode === 'deposit' ? 'POST' : 'PUT')
      done(mode === 'deposit' ? '款项已入账' : '客户信用已更新')
    }}>
    <p className="muted">当前余额 {yuan(user.balance)}</p>
    {mode === 'deposit' ? <Field label="入账金额（元）"><input name="amount" type="number" min="0.01" max="1000000" step="0.01" required/></Field>
      : <><Field label="信用等级"><select value={level} onChange={event => setLevel(Number(event.target.value))}>
        <option value={1}>1 级 · 九折 · 不可透支</option><option value={2}>2 级 · 八五折 · 不可透支</option>
        <option value={3}>3 级 · 八五折 · 限额透支</option><option value={4}>4 级 · 八折 · 限额透支</option>
        <option value={5}>5 级 · 七五折 · 透支无上限</option>
      </select></Field>{limited && <Field label="透支额度（元）"><input name="limit" type="number" min="0.01" max="1000000" step="0.01" defaultValue={Number(user.credit_limit) || ''} required/></Field>}</>}
  </FormDialog>
}

export function SupplierEditor({ supplier, close, done }: Actions & { supplier?: Supplier }) {
  return <FormDialog title={supplier ? '编辑供应商' : '添加供应商'} submitLabel="保存供应商" close={close} onSubmit={async data => {
    await send(supplier ? `/staff/suppliers/${supplier.id}` : '/staff/suppliers', values(data), supplier ? 'PUT' : 'POST'); done('供应商信息已保存')
  }}>
    <Field label="供应商名称"><input name="name" required maxLength={100} defaultValue={supplier?.name}/></Field>
    <Field label="联系人"><input name="contact" required maxLength={80} defaultValue={supplier?.contact}/></Field>
    <Field label="邮箱"><input name="email" type="email" required maxLength={200} defaultValue={supplier?.email}/></Field>
    <Field label="联系电话"><input name="phone" type="tel" required maxLength={40} defaultValue={supplier?.phone}/></Field>
    {!supplier && <><Field label="登录账号"><input name="username" required minLength={3} maxLength={32} pattern="[a-zA-Z0-9_\-]+"/></Field>
      <Field label="初始密码"><input name="password" type="password" required minLength={8} maxLength={128} autoComplete="new-password"/></Field></>}
  </FormDialog>
}

export function OfferEditor({ offer, close, done }: Actions & { offer?: Offer }) {
  return <FormDialog title={offer ? '修改供货信息' : '发布供货信息'} submitLabel="保存供货信息" close={close} onSubmit={async data => {
    await send('/supplier/offers', { ...values(data), available: Number(data.get('available')) }); done('供货信息已发布')
  }}>
    <Field label="书号"><input name="book_no" required maxLength={32} readOnly={Boolean(offer)} defaultValue={offer?.book_no}/></Field>
    <Field label="书名"><input name="title" required maxLength={120} defaultValue={offer?.title}/></Field>
    <Field label="出版社"><input name="publisher" required maxLength={100} defaultValue={offer?.publisher}/></Field>
    <Field label="供货价（元）"><input name="cost" required type="number" min="0.01" max="999999.99" step="0.01" defaultValue={offer?.cost}/></Field>
    <Field label="可供数量"><input name="available" required type="number" min="0" max="100000" defaultValue={offer?.available}/></Field>
  </FormDialog>
}
