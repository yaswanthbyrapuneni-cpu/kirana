import { useEffect, useRef, useState } from 'react'
import { MapPin, Crosshair, Loader2 } from 'lucide-react'

interface LocationPickerProps {
  lat: string
  lng: string
  onChange: (lat: string, lng: string) => void
}

export function LocationPicker({ lat, lng, onChange }: LocationPickerProps) {
  const mapRef = useRef<HTMLDivElement>(null)
  const mapInstanceRef = useRef<any>(null)
  const markerRef = useRef<any>(null)
  const [locating, setLocating] = useState(false)
  const [mapReady, setMapReady] = useState(false)

  // Dynamically import leaflet to avoid SSR issues
  useEffect(() => {
    let L: any

    async function initMap() {
      if (!mapRef.current || mapInstanceRef.current) return

      L = await import('leaflet')
      await import('leaflet/dist/leaflet.css')

      // Fix default marker icon path issue with Vite
      delete (L.Icon.Default.prototype as any)._getIconUrl
      L.Icon.Default.mergeOptions({
        iconRetinaUrl: 'https://unpkg.com/leaflet@1.9.4/dist/images/marker-icon-2x.png',
        iconUrl: 'https://unpkg.com/leaflet@1.9.4/dist/images/marker-icon.png',
        shadowUrl: 'https://unpkg.com/leaflet@1.9.4/dist/images/marker-shadow.png',
      })

      const initialLat = parseFloat(lat) || 17.6868
      const initialLng = parseFloat(lng) || 83.2185

      const map = L.map(mapRef.current).setView([initialLat, initialLng], 14)

      L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
        attribution: '© OpenStreetMap contributors',
      }).addTo(map)

      const marker = L.marker([initialLat, initialLng], { draggable: true }).addTo(map)
      marker.bindPopup('Store location').openPopup()

      // Drag marker to update coordinates
      marker.on('dragend', () => {
        const pos = marker.getLatLng()
        onChange(pos.lat.toFixed(6), pos.lng.toFixed(6))
      })

      // Click on map to move marker
      map.on('click', (e: any) => {
        marker.setLatLng(e.latlng)
        onChange(e.latlng.lat.toFixed(6), e.latlng.lng.toFixed(6))
      })

      mapInstanceRef.current = map
      markerRef.current = marker
      setMapReady(true)
    }

    initMap()

    return () => {
      if (mapInstanceRef.current) {
        mapInstanceRef.current.remove()
        mapInstanceRef.current = null
        markerRef.current = null
      }
    }
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // Update marker when lat/lng change externally (e.g. from GPS button)
  useEffect(() => {
    if (!mapInstanceRef.current || !markerRef.current) return
    const parsedLat = parseFloat(lat)
    const parsedLng = parseFloat(lng)
    if (isNaN(parsedLat) || isNaN(parsedLng)) return
    markerRef.current.setLatLng([parsedLat, parsedLng])
    mapInstanceRef.current.setView([parsedLat, parsedLng], 16)
  }, [lat, lng])

  const handleUseMyLocation = () => {
    if (!navigator.geolocation) return
    setLocating(true)
    navigator.geolocation.getCurrentPosition(
      (pos) => {
        const { latitude, longitude } = pos.coords
        onChange(latitude.toFixed(6), longitude.toFixed(6))
        setLocating(false)
      },
      () => setLocating(false),
      { enableHighAccuracy: true, timeout: 10000 },
    )
  }

  return (
    <div className="space-y-2">
      <div className="flex items-center justify-between">
        <label className="text-xs text-muted-foreground font-medium">Store Location *</label>
        <button
          type="button"
          onClick={handleUseMyLocation}
          disabled={locating}
          className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-medium bg-primary/10 text-primary border border-primary/20 hover:bg-primary/20 transition-colors disabled:opacity-50"
        >
          {locating
            ? <><Loader2 size={12} className="animate-spin" /> Getting location...</>
            : <><Crosshair size={12} /> Use My Location</>
          }
        </button>
      </div>

      {/* Map */}
      <div className="relative rounded-xl overflow-hidden border border-border" style={{ height: 240 }}>
        <div ref={mapRef} className="w-full h-full" />
        {!mapReady && (
          <div className="absolute inset-0 flex items-center justify-center bg-muted">
            <Loader2 size={20} className="animate-spin text-muted-foreground" />
          </div>
        )}
        <div className="absolute bottom-2 left-2 bg-black/60 text-white text-[10px] px-2 py-1 rounded-lg pointer-events-none">
          Click on map or drag pin to set location
        </div>
      </div>

      {/* Coordinate display */}
      <div className="flex gap-2">
        <div className="flex-1 flex items-center gap-1.5 bg-muted rounded-lg px-3 py-2 text-xs text-muted-foreground">
          <MapPin size={11} />
          <span className="font-mono">{lat || '—'}</span>
          <span className="text-muted-foreground/50">,</span>
          <span className="font-mono">{lng || '—'}</span>
        </div>
      </div>
    </div>
  )
}
