import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/widgets/app_toast.dart';
import '../../services/map_service.dart';

/// Halaman Peta OpenStreetMaps untuk lokasi Koperasi, Supplier, dan Polyline rute menuju Koperasi.
class KoperasiMapPage extends StatefulWidget {
  final Color accentColor;
  final bool allowEditLocation;

  const KoperasiMapPage({
    super.key,
    this.accentColor = const Color(0xFF00796B),
    this.allowEditLocation = true,
  });

  static Future<void> open(
    BuildContext context, {
    Color accentColor = const Color(0xFF00796B),
    bool allowEditLocation = true,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => KoperasiMapPage(
          accentColor: accentColor,
          allowEditLocation: allowEditLocation,
        ),
      ),
    );
  }

  @override
  State<KoperasiMapPage> createState() => _KoperasiMapPageState();
}

class _KoperasiMapPageState extends State<KoperasiMapPage> {
  final MapService _mapService = MapService();
  final MapController _mapController = MapController();

  bool _isLoading = true;
  bool _isLoadingRoute = false;
  String? _errorMessage;

  KoperasiLocation? _koperasi;
  List<SupplierMapPoint> _suppliers = [];
  SupplierMapPoint? _selectedSupplier;
  RoutePolylineResult? _activeRoute;

  @override
  void initState() {
    super.initState();
    _loadLocations();
  }

  Future<void> _loadLocations({int? keepSelectedSupplierId}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final payload = await _mapService.getLocations();
    if (!mounted) return;

    if (payload == null) {
      setState(() {
        _errorMessage = 'Gagal memuat data lokasi peta dari server.';
        _isLoading = false;
      });
      return;
    }

    SupplierMapPoint? selected;
    if (payload.suppliers.isNotEmpty) {
      if (keepSelectedSupplierId != null) {
        selected = payload.suppliers.firstWhere(
          (s) => s.id == keepSelectedSupplierId,
          orElse: () => payload.suppliers.first,
        );
      } else {
        selected = payload.suppliers.first;
      }
    }

    setState(() {
      _koperasi = payload.koperasi;
      _suppliers = payload.suppliers;
      _selectedSupplier = selected;
      _isLoading = false;
    });

    if (selected != null) {
      await _selectSupplier(selected, fitMap: true);
    } else {
      _focusKoperasi();
    }
  }

  void _focusKoperasi() {
    if (_koperasi == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController.move(_koperasi!.latLng, 15.0);
    });
  }

  Future<void> _selectSupplier(SupplierMapPoint supplier, {bool fitMap = true}) async {
    if (_koperasi == null) return;

    setState(() {
      _selectedSupplier = supplier;
      _isLoadingRoute = true;
    });

    final route = await _mapService.getRouteToKoperasi(
      supplier.latLng,
      _koperasi!.latLng,
    );
    if (!mounted) return;

    setState(() {
      _activeRoute = route;
      _isLoadingRoute = false;
    });

    if (fitMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final points = <LatLng>[
          _koperasi!.latLng,
          supplier.latLng,
          ...route.points,
        ];
        final bounds = LatLngBounds.fromPoints(points);
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: bounds,
            padding: const EdgeInsets.fromLTRB(56, 72, 56, 210),
            maxZoom: 16.0,
          ),
        );
      });
    }
  }

  Future<void> _handleLongPress(LatLng point) async {
    if (!widget.allowEditLocation || _koperasi == null) return;

    final selected = _selectedSupplier;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                'Pindahkan Titik Lokasi',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Koordinat dipilih: ${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                tileColor: const Color(0xFFF8FAFC),
                leading: CircleAvatar(
                  backgroundColor: widget.accentColor.withValues(alpha: 0.14),
                  child: Icon(Icons.store_rounded, color: widget.accentColor, size: 20),
                ),
                title: const Text('Jadikan Lokasi Koperasi', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(_koperasi!.name, style: const TextStyle(fontSize: 12)),
                onTap: () async {
                  Navigator.pop(ctx);
                  final ok = await _mapService.updateKoperasiLocation(point);
                  if (!mounted) return;
                  if (ok) {
                    AppToast.updated(context, 'Titik lokasi Koperasi diperbarui');
                    _loadLocations(keepSelectedSupplierId: selected?.id);
                  } else {
                    AppToast.error(context, 'Gagal memperbarui titik Koperasi');
                  }
                },
              ),
              if (selected != null) ...[
                const SizedBox(height: 8),
                ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  tileColor: const Color(0xFFF8FAFC),
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFFFF7ED),
                    child: Icon(Icons.local_shipping_rounded, color: Color(0xFFEA580C), size: 20),
                  ),
                  title: Text(
                    'Jadikan Lokasi ${selected.name}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                  subtitle: const Text('Perbarui marker supplier & hitung ulang rute', style: TextStyle(fontSize: 12)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final ok = await _mapService.updateSupplierLocation(selected.id, point);
                    if (!mounted) return;
                    if (ok) {
                      AppToast.updated(context, 'Lokasi ${selected.name} diperbarui');
                      _loadLocations(keepSelectedSupplierId: selected.id);
                    } else {
                      AppToast.error(context, 'Gagal memperbarui lokasi supplier');
                    }
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: widget.accentColor,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Peta Koperasi & Supplier',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              'OpenStreetMap • Marker & Polyline Rute',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Fokus ke Koperasi',
            icon: const Icon(Icons.my_location_rounded),
            onPressed: _focusKoperasi,
          ),
          IconButton(
            tooltip: 'Muat Ulang Peta',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadLocations(keepSelectedSupplierId: _selectedSupplier?.id),
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(color: widget.accentColor),
            )
          : _errorMessage != null || _koperasi == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.map_outlined, size: 56, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage ?? 'Data peta tidak tersedia.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _loadLocations,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Coba Lagi'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.accentColor,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  children: [
                    RepaintBoundary(
                      child: FlutterMap(
                        mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _koperasi!.latLng,
                        initialZoom: 13.5,
                        onLongPress: (_, point) => _handleLongPress(point),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.kopdes.koperasi_mobile',
                        ),
                        if (_activeRoute != null && _activeRoute!.points.length >= 2)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: _activeRoute!.points,
                                strokeWidth: 5.0,
                                color: widget.accentColor,
                                borderStrokeWidth: 1.5,
                                borderColor: Colors.white,
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            // Marker Koperasi (Titik Tujuan Utama)
                            Marker(
                              point: _koperasi!.latLng,
                              width: 140,
                              height: 68,
                              alignment: Alignment.topCenter,
                              child: GestureDetector(
                                onTap: _focusKoperasi,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: widget.accentColor,
                                        borderRadius: BorderRadius.circular(8),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.2),
                                            blurRadius: 4,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Text(
                                        _koperasi!.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: widget.accentColor,
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2.5),
                                      ),
                                      child: const Icon(Icons.store_rounded, color: Colors.white, size: 18),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Marker Supplier
                            ..._suppliers.map((sup) {
                              final isSelected = _selectedSupplier?.id == sup.id;
                              return Marker(
                                point: sup.latLng,
                                width: 130,
                                height: 64,
                                alignment: Alignment.topCenter,
                                child: GestureDetector(
                                  onTap: () => _selectSupplier(sup),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: isSelected ? const Color(0xFFEA580C) : Colors.white,
                                          borderRadius: BorderRadius.circular(7),
                                          border: Border.all(
                                            color: const Color(0xFFEA580C),
                                            width: 1,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.14),
                                              blurRadius: 3,
                                            ),
                                          ],
                                        ),
                                        child: Text(
                                          sup.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: isSelected ? Colors.white : const Color(0xFF0F172A),
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Container(
                                        padding: EdgeInsets.all(isSelected ? 6 : 4),
                                        decoration: BoxDecoration(
                                          color: isSelected ? const Color(0xFFEA580C) : const Color(0xFFF97316),
                                          shape: BoxShape.circle,
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                        child: Icon(
                                          Icons.local_shipping_rounded,
                                          color: Colors.white,
                                          size: isSelected ? 16 : 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ],
                    ),
                    ),
                    // Info Tip Atas
                    if (widget.allowEditLocation)
                      Positioned(
                        top: 10,
                        left: 12,
                        right: 12,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Tap supplier untuk rute • Tekan tahan peta untuk atur pin',
                              style: TextStyle(color: Colors.white, fontSize: 11),
                            ),
                          ),
                        ),
                      ),
                    // Panel Info Rute & Pilih Supplier di Bawah
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: SafeArea(
                        top: false,
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_selectedSupplier != null) ...[
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF7ED),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.route_rounded,
                                        color: Color(0xFFEA580C),
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${_selectedSupplier!.name} → ${_koperasi!.name}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          if (_isLoadingRoute)
                                            const Text(
                                              'Menghitung polyline rute...',
                                              style: TextStyle(fontSize: 11, color: Colors.grey),
                                            )
                                          else if (_activeRoute != null)
                                            Text(
                                              '${_activeRoute!.distanceKm.toStringAsFixed(2)} km • ~${_activeRoute!.durationMinutes} mnt (${_activeRoute!.isRoadRoute ? 'Rute Jalan OSM' : 'Garis Lurus'})',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: widget.accentColor,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                              ],
                              if (_suppliers.isEmpty)
                                Text(
                                  'Belum ada supplier aktif terdaftar.',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                )
                              else
                                SizedBox(
                                  height: 36,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: _suppliers.length,
                                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                                    itemBuilder: (context, index) {
                                      final sup = _suppliers[index];
                                      final isSelected = _selectedSupplier?.id == sup.id;
                                      return ChoiceChip(
                                        label: Text(sup.name),
                                        selected: isSelected,
                                        selectedColor: widget.accentColor.withValues(alpha: 0.14),
                                        backgroundColor: const Color(0xFFF1F5F9),
                                        side: BorderSide(
                                          color: isSelected ? widget.accentColor : Colors.transparent,
                                        ),
                                        labelStyle: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                          color: isSelected ? widget.accentColor : Colors.grey.shade800,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        onSelected: (_) => _selectSupplier(sup),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
