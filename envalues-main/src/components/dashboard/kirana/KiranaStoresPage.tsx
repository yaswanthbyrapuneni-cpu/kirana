import { useState } from 'react'
import { Plus, Store, Pencil, Trash2, X, Save, Loader2, MapPin, Phone, CheckCircle, XCircle } from 'lucide-react'
import { useKiranaStores, type KiranaStore } from '@/hooks/useKiranaData'
import { useToast } from '@/hooks/use-toast'
import { LocationPicker } from './LocationPicker'

const CATEGORIES = ['Vegetables', 'Fruits', 'Dairy', 'Grains', 'Meat & Fish', 'Snacks', 'Beverages', 'General']

const EMPTY_FORM = {
  store_name: '',
  owner_name: '',
  owner_whatsapp: '',
  address: '',
  latitude: '',
  longitude: '',
  city: 'vizag',
  categories: [] as string[],
  status: 'active' as 'active' | 'inactive',
}

type FormState = typeof EMPTY_FORM

function StoreForm({
  initial,
  onSave,
  onCancel,
  saving,
}: {
  initial: FormState
  onSave: (form: FormState) => Promise<boolean>
  onCancel: () => void
  saving: boolean
}) {
  const [form, setForm] = useState<FormState>(initial)

  const set = (key: keyof FormState, value: unknown) =>
    setForm((f) => ({ ...f, [key]: value }))

  const toggleCategory = (cat: string) =>
    set('categories', form.categories.includes(cat)
      ? form.categories.filter((c) => c !== cat)
      : [...form.categories, cat])

  const handleSave = async () => {
    if (!form.store_name.trim() || !form.owner_whatsapp.trim() || !form.latitude || !form.longitude) return
    await onSave(form)
  }

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4">
      <div className="bg-card border border-border rounded-xl shadow-2xl w-full max-w-lg max-h-[90vh] overflow-y-auto">
        <div className="px-5 py-4 border-b border-border flex items-center justify-between">
          <h2 className="text-sm font-semibold text-foreground">
            {initial.store_name ? 'Edit Store' : 'Add Store'}
          </h2>
          <button onClick={onCancel} className="text-muted-foreground hover:text-foreground">
            <X size={16} />
          </button>
        </div>

        <div className="p-5 space-y-4">
          <div className="grid grid-cols-2 gap-3">
            <div>
              <label className="text-xs text-muted-foreground mb-1 block">Store name *</label>
              <input
                className="w-full bg-muted rounded-lg px-3 py-2 text-sm text-foreground border border-border focus:outline-none focus:ring-1 focus:ring-primary"
                value={form.store_name}
                onChange={(e) => set('store_name', e.target.value)}
                placeholder="Sri Rama Kirana"
              />
            </div>
            <div>
              <label className="text-xs text-muted-foreground mb-1 block">Owner name *</label>
              <input
                className="w-full bg-muted rounded-lg px-3 py-2 text-sm text-foreground border border-border focus:outline-none focus:ring-1 focus:ring-primary"
                value={form.owner_name}
                onChange={(e) => set('owner_name', e.target.value)}
                placeholder="Raju"
              />
            </div>
          </div>

          <div>
            <label className="text-xs text-muted-foreground mb-1 block">Owner WhatsApp *</label>
            <input
              className="w-full bg-muted rounded-lg px-3 py-2 text-sm text-foreground border border-border focus:outline-none focus:ring-1 focus:ring-primary"
              value={form.owner_whatsapp}
              onChange={(e) => set('owner_whatsapp', e.target.value)}
              placeholder="+919876543210"
            />
            <p className="text-[11px] text-muted-foreground mt-1">Personal WhatsApp number (E.164 format)</p>
          </div>

          <div>
            <label className="text-xs text-muted-foreground mb-1 block">Address</label>
            <input
              className="w-full bg-muted rounded-lg px-3 py-2 text-sm text-foreground border border-border focus:outline-none focus:ring-1 focus:ring-primary"
              value={form.address}
              onChange={(e) => set('address', e.target.value)}
              placeholder="Door No. 4-12, Gandhi Nagar, Vizag"
            />
          </div>

          <LocationPicker
            lat={form.latitude}
            lng={form.longitude}
            onChange={(lat, lng) => { set('latitude', lat); set('longitude', lng) }}
          />

          <div>
            <label className="text-xs text-muted-foreground mb-1 block">City</label>
            <input
              className="w-full bg-muted rounded-lg px-3 py-2 text-sm text-foreground border border-border focus:outline-none focus:ring-1 focus:ring-primary"
              value={form.city}
              onChange={(e) => set('city', e.target.value)}
            />
          </div>

          <div>
            <label className="text-xs text-muted-foreground mb-2 block">Categories</label>
            <div className="flex flex-wrap gap-2">
              {CATEGORIES.map((cat) => (
                <button
                  key={cat}
                  onClick={() => toggleCategory(cat)}
                  className={[
                    'px-2.5 py-1 rounded-full text-xs font-medium border transition-colors',
                    form.categories.includes(cat)
                      ? 'bg-primary/15 text-primary border-primary/30'
                      : 'bg-muted text-muted-foreground border-border hover:border-primary/40',
                  ].join(' ')}
                >
                  {cat}
                </button>
              ))}
            </div>
          </div>

          <div>
            <label className="text-xs text-muted-foreground mb-1 block">Status</label>
            <div className="flex gap-3">
              {(['active', 'inactive'] as const).map((s) => (
                <button
                  key={s}
                  onClick={() => set('status', s)}
                  className={[
                    'flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-medium border transition-colors',
                    form.status === s
                      ? s === 'active'
                        ? 'bg-green-500/15 text-green-400 border-green-500/30'
                        : 'bg-red-500/15 text-red-400 border-red-500/30'
                      : 'bg-muted text-muted-foreground border-border',
                  ].join(' ')}
                >
                  {s === 'active' ? <CheckCircle size={12} /> : <XCircle size={12} />}
                  {s.charAt(0).toUpperCase() + s.slice(1)}
                </button>
              ))}
            </div>
          </div>
        </div>

        <div className="px-5 py-4 border-t border-border flex justify-end gap-2">
          <button
            onClick={onCancel}
            className="px-4 py-2 rounded-lg text-sm text-muted-foreground hover:text-foreground hover:bg-muted transition-colors"
          >
            Cancel
          </button>
          <button
            onClick={handleSave}
            disabled={saving || !form.store_name.trim() || !form.owner_whatsapp.trim() || !form.latitude || !form.longitude}
            className="flex items-center gap-1.5 px-4 py-2 rounded-lg text-sm font-medium bg-primary text-primary-foreground hover:bg-primary/90 disabled:opacity-50 disabled:cursor-not-allowed transition-colors"
          >
            {saving ? <Loader2 size={14} className="animate-spin" /> : <Save size={14} />}
            Save Store
          </button>
        </div>
      </div>
    </div>
  )
}

export default function KiranaStoresPage() {
  const { stores, loading, addStore, updateStore, deleteStore, saving } = useKiranaStores()
  const { toast } = useToast()
  const [showForm, setShowForm] = useState(false)
  const [editingStore, setEditingStore] = useState<KiranaStore | null>(null)
  const [deletingId, setDeletingId] = useState<string | null>(null)

  const handleSave = async (form: FormState) => {
    const payload = {
      store_name: form.store_name.trim(),
      owner_name: form.owner_name.trim(),
      owner_whatsapp: form.owner_whatsapp.trim(),
      address: form.address.trim() || null,
      latitude: parseFloat(form.latitude),
      longitude: parseFloat(form.longitude),
      city: form.city.trim() || 'vizag',
      categories: form.categories,
      status: form.status,
    }

    let ok = false
    if (editingStore) {
      ok = await updateStore(editingStore.id, payload)
    } else {
      ok = await addStore(payload)
    }

    if (ok) {
      toast({ title: editingStore ? 'Store updated' : 'Store added' })
      setShowForm(false)
      setEditingStore(null)
    } else {
      toast({ title: 'Failed to save store', variant: 'destructive' })
    }
    return ok
  }

  const handleDelete = async (id: string) => {
    setDeletingId(id)
    const ok = await deleteStore(id)
    setDeletingId(null)
    if (ok) {
      toast({ title: 'Store deleted' })
    } else {
      toast({ title: 'Failed to delete store', variant: 'destructive' })
    }
  }

  const openEdit = (store: KiranaStore) => {
    setEditingStore(store)
    setShowForm(true)
  }

  const closeForm = () => {
    setShowForm(false)
    setEditingStore(null)
  }

  const formInitial: FormState = editingStore
    ? {
        store_name: editingStore.store_name,
        owner_name: editingStore.owner_name,
        owner_whatsapp: editingStore.owner_whatsapp,
        address: editingStore.address ?? '',
        latitude: String(editingStore.latitude),
        longitude: String(editingStore.longitude),
        city: editingStore.city,
        categories: editingStore.categories ?? [],
        status: editingStore.status as 'active' | 'inactive',
      }
    : EMPTY_FORM

  return (
    <div className="space-y-6 max-w-4xl">
      {/* Header */}
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-lg font-semibold text-foreground">Kirana Stores</h1>
          <p className="text-sm text-muted-foreground mt-0.5">
            Manage stores in your kirana marketplace. Customers discover these via WhatsApp.
          </p>
        </div>
        <button
          onClick={() => { setEditingStore(null); setShowForm(true) }}
          className="flex items-center gap-1.5 px-3 py-2 rounded-lg text-sm font-medium bg-primary text-primary-foreground hover:bg-primary/90 transition-colors"
        >
          <Plus size={15} />
          Add Store
        </button>
      </div>

      {/* Stats strip */}
      <div className="grid grid-cols-3 gap-3">
        {[
          { label: 'Total Stores', value: stores.length },
          { label: 'Active', value: stores.filter((s) => s.status === 'active').length },
          { label: 'Inactive', value: stores.filter((s) => s.status === 'inactive').length },
        ].map((stat) => (
          <div key={stat.label} className="bg-card border border-border rounded-xl px-4 py-3">
            <p className="text-xs text-muted-foreground">{stat.label}</p>
            <p className="text-2xl font-semibold text-foreground mt-1">{stat.value}</p>
          </div>
        ))}
      </div>

      {/* Store list */}
      {loading ? (
        <div className="flex items-center justify-center py-16">
          <Loader2 size={24} className="animate-spin text-muted-foreground" />
        </div>
      ) : stores.length === 0 ? (
        <div className="flex flex-col items-center justify-center py-16 text-center">
          <Store size={40} className="text-muted-foreground/40 mb-4" />
          <p className="text-sm font-medium text-foreground">No stores yet</p>
          <p className="text-xs text-muted-foreground mt-1">Add your first kirana store to get started</p>
        </div>
      ) : (
        <div className="space-y-2">
          {stores.map((store) => (
            <div
              key={store.id}
              className="bg-card border border-border rounded-xl px-4 py-3 flex items-start gap-3"
            >
              <div className="w-9 h-9 rounded-lg bg-primary/10 flex items-center justify-center shrink-0 mt-0.5">
                <Store size={16} className="text-primary" />
              </div>

              <div className="flex-1 min-w-0">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="text-sm font-medium text-foreground">{store.store_name}</span>
                  <span
                    className={[
                      'px-2 py-0.5 rounded-full text-[11px] font-medium border',
                      store.status === 'active'
                        ? 'bg-green-500/15 text-green-400 border-green-500/30'
                        : 'bg-red-500/15 text-red-400 border-red-500/30',
                    ].join(' ')}
                  >
                    {store.status}
                  </span>
                </div>
                <p className="text-xs text-muted-foreground mt-0.5">{store.owner_name}</p>

                <div className="flex flex-wrap gap-3 mt-2">
                  {store.address && (
                    <span className="flex items-center gap-1 text-[11px] text-muted-foreground">
                      <MapPin size={11} />
                      {store.address}
                    </span>
                  )}
                  <span className="flex items-center gap-1 text-[11px] text-muted-foreground">
                    <Phone size={11} />
                    {store.owner_whatsapp}
                  </span>
                  <span className="flex items-center gap-1 text-[11px] text-muted-foreground">
                    <MapPin size={11} />
                    {Number(store.latitude).toFixed(4)}, {Number(store.longitude).toFixed(4)}
                  </span>
                </div>

                {store.categories && store.categories.length > 0 && (
                  <div className="flex flex-wrap gap-1.5 mt-2">
                    {store.categories.map((cat) => (
                      <span key={cat} className="px-2 py-0.5 rounded-full text-[10px] bg-muted text-muted-foreground border border-border">
                        {cat}
                      </span>
                    ))}
                  </div>
                )}
              </div>

              <div className="flex items-center gap-1 shrink-0">
                <button
                  onClick={() => openEdit(store)}
                  className="p-2 rounded-lg text-muted-foreground hover:text-foreground hover:bg-muted transition-colors"
                  title="Edit"
                >
                  <Pencil size={14} />
                </button>
                <button
                  onClick={() => handleDelete(store.id)}
                  disabled={deletingId === store.id}
                  className="p-2 rounded-lg text-muted-foreground hover:text-red-400 hover:bg-red-500/10 transition-colors disabled:opacity-40"
                  title="Delete"
                >
                  {deletingId === store.id
                    ? <Loader2 size={14} className="animate-spin" />
                    : <Trash2 size={14} />}
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {showForm && (
        <StoreForm
          initial={formInitial}
          onSave={handleSave}
          onCancel={closeForm}
          saving={saving}
        />
      )}
    </div>
  )
}
