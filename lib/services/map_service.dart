import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../core/config/api_config.dart';

class KoperasiLocation {
  final String name;
  final String address;
  final String phone;
  final double latitude;
  final double longitude;

  const KoperasiLocation({
    required this.name,
    required this.address,
    required this.phone,
    required this.latitude,
    required this.longitude,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  factory KoperasiLocation.fromJson(Map<String, dynamic> json) {
    return KoperasiLocation(
      name: json['name']?.toString() ?? 'Koperasi Digital',
      address: json['address']?.toString() ?? '-',
      phone: json['phone']?.toString() ?? '-',
      latitude: (json['latitude'] as num?)?.toDouble() ?? -7.8166,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 112.0114,
    );
  }
}

class SupplierMapPoint {
  final int id;
  final String code;
  final String name;
  final String? contactPerson;
  final String? phone;
  final String address;
  final double latitude;
  final double longitude;
  final bool isEstimatedCoord;
  final int totalSupplyEvents;

  const SupplierMapPoint({
    required this.id,
    required this.code,
    required this.name,
    this.contactPerson,
    this.phone,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.isEstimatedCoord = false,
    this.totalSupplyEvents = 0,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  factory SupplierMapPoint.fromJson(Map<String, dynamic> json) {
    return SupplierMapPoint(
      id: (json['id'] as num?)?.toInt() ?? 0,
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Supplier',
      contactPerson: json['contactPerson']?.toString(),
      phone: json['phone']?.toString(),
      address: json['address']?.toString() ?? '-',
      latitude: (json['latitude'] as num?)?.toDouble() ?? -7.8166,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 112.0114,
      isEstimatedCoord: json['isEstimatedCoord'] == true,
      totalSupplyEvents: (json['totalSupplyEvents'] as num?)?.toInt() ?? 0,
    );
  }
}

class MapLocationsPayload {
  final KoperasiLocation koperasi;
  final List<SupplierMapPoint> suppliers;

  const MapLocationsPayload({
    required this.koperasi,
    required this.suppliers,
  });
}

class RoutePolylineResult {
  final List<LatLng> points;
  final double distanceKm;
  final int durationMinutes;
  final bool isRoadRoute;

  const RoutePolylineResult({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    required this.isRoadRoute,
  });
}

class MapService {
  Future<MapLocationsPayload?> getLocations() async {
    try {
      final uri = Uri.parse('${ApiConfig.mapUrl}/locations');
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body) as Map<String, dynamic>;
        if (decoded['success'] == true && decoded['data'] is Map<String, dynamic>) {
          final data = decoded['data'] as Map<String, dynamic>;
          final koperasi = KoperasiLocation.fromJson(
            (data['koperasi'] as Map<String, dynamic>?) ?? {},
          );
          final suppliers = (data['suppliers'] as List<dynamic>? ?? [])
              .map((e) => SupplierMapPoint.fromJson(e as Map<String, dynamic>))
              .toList();
          return MapLocationsPayload(koperasi: koperasi, suppliers: suppliers);
        }
      }
      return null;
    } catch (e) {
      debugPrint('MapService getLocations error: $e');
      return null;
    }
  }

  /// Mengambil rute jalan raya (polyline) menuju Koperasi via OSRM,
  /// dengan fallback garis langsung Haversine jika OSRM sedang tidak terjangkau.
  Future<RoutePolylineResult> getRouteToKoperasi(LatLng from, LatLng to) async {
    try {
      final url =
          'https://router.project-osrm.org/route/v1/driving/${from.longitude},${from.latitude};${to.longitude},${to.latitude}?overview=full&geometries=geojson';
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body) as Map<String, dynamic>;
        final routes = decoded['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final firstRoute = routes.first as Map<String, dynamic>;
          final geometry = firstRoute['geometry'] as Map<String, dynamic>?;
          final coords = geometry?['coordinates'] as List<dynamic>? ?? [];
          final points = coords
              .map((c) {
                final pair = c as List<dynamic>;
                return LatLng((pair[1] as num).toDouble(), (pair[0] as num).toDouble());
              })
              .toList();

          if (points.length >= 2) {
            final distMeters = (firstRoute['distance'] as num?)?.toDouble() ?? 0.0;
            final durSeconds = (firstRoute['duration'] as num?)?.toDouble() ?? 0.0;
            return RoutePolylineResult(
              points: points,
              distanceKm: distMeters / 1000.0,
              durationMinutes: (durSeconds / 60.0).ceil().clamp(1, 999),
              isRoadRoute: true,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('MapService OSRM fallback: $e');
    }

    final meters = const Distance().as(LengthUnit.Meter, from, to);
    final km = meters / 1000.0;
    final mins = ((km / 30.0) * 60.0).ceil().clamp(1, 999);
    return RoutePolylineResult(
      points: [from, to],
      distanceKm: km,
      durationMinutes: mins,
      isRoadRoute: false,
    );
  }

  Future<bool> updateKoperasiLocation(LatLng point) async {
    try {
      final uri = Uri.parse('${ApiConfig.mapUrl}/koperasi-location');
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'latitude': point.latitude,
              'longitude': point.longitude,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      debugPrint('MapService updateKoperasiLocation error: $e');
      return false;
    }
  }

  Future<bool> updateSupplierLocation(int supplierId, LatLng point) async {
    try {
      final uri = Uri.parse('${ApiConfig.mapUrl}/suppliers/$supplierId/location');
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'latitude': point.latitude,
              'longitude': point.longitude,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      debugPrint('MapService updateSupplierLocation error: $e');
      return false;
    }
  }
}
