import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/food_stall.dart';
import '../providers/stalls_provider.dart';
import '../services/maps_launcher.dart';
import '../widgets/common.dart';
import '../widgets/location_sheet.dart';
import 'home_screen.dart' show openStall;

class MapScreen extends StatefulWidget {
  final bool active;
  const MapScreen({super.key, required this.active});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GoogleMapController? _controller;
  bool _everActive = false;
  LatLng? _lastCenter;

  @override
  Widget build(BuildContext context) {
    if (widget.active) _everActive = true;
    // Don't create the native map until the tab is first opened.
    if (!_everActive) return const SizedBox.shrink();

    final p = context.watch<StallsProvider>();
    final me = LatLng(p.lat, p.lng);

    // The search location changed (picked another place / back to GPS): follow it.
    if (_lastCenter != null && (_lastCenter != me)) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _controller?.animateCamera(CameraUpdate.newLatLngZoom(me, 15)));
    }
    _lastCenter = me;

    final markers = <Marker>{
      if (!p.usingGps)
        Marker(
          markerId: const MarkerId('search_center'),
          position: me,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: InfoWindow(title: 'Searching here', snippet: p.locationLabel),
        ),
      for (final s in p.stalls.where((s) => s.hasCoordinates))
        Marker(
          markerId: MarkerId(s.id),
          position: LatLng(s.latitude, s.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(Crowd.markerHue(s.crowd)),
          infoWindow: InfoWindow(title: s.name, snippet: s.location),
          onTap: () => _showSheet(s),
        ),
    };

    return Scaffold(
      body: Stack(children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(target: me, zoom: 15),
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          markers: markers,
          onMapCreated: (c) => _controller = c,
        ),
        // Header
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(
                16, MediaQuery.of(context).padding.top + 8, 16, 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark]),
            ),
            child: Row(children: [
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Nearby Food Places',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                  SizedBox(height: 6),
                  LocationChip(),
                ]),
              ),
              if (p.isLoading)
                const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
              else
                IconButton(
                  icon: const Icon(Icons.refresh, color: Colors.white),
                  onPressed: () {
                    showSnack(context, 'Loading nearby food places...');
                    p.refresh();
                  },
                ),
            ]),
          ),
        ),
        // Legend
        Positioned(
          left: 12,
          bottom: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
            ),
            child: const Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LegendRow('low'),
                  SizedBox(height: 4),
                  _LegendRow('moderate'),
                  SizedBox(height: 4),
                  _LegendRow('high'),
                ]),
          ),
        ),
        Positioned(
          right: 12,
          bottom: 16,
          child: FloatingActionButton.small(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.primary,
            onPressed: () =>
                _controller?.animateCamera(CameraUpdate.newLatLngZoom(me, 15)),
            child: const Icon(Icons.my_location),
          ),
        ),
      ]),
    );
  }

  void _showSheet(FoodStall s) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: AppColors.gray300, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            StallImage(
                url: s.imageUrl,
                width: 72,
                height: 72,
                radius: BorderRadius.circular(12)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name,
                    style:
                        const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('${s.location} · ${s.distance}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 6),
                Row(children: [
                  Text(ratingText(s),
                      style: const TextStyle(
                          color: AppColors.star, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  Text(Crowd.labelWithEmoji(s.crowd),
                      style: TextStyle(
                          color: Crowd.color(s.crowd),
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                onPressed: () {
                  Navigator.pop(ctx);
                  openStall(context, s);
                },
                child: const Text('View Details'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                onPressed: () => navigateTo(s),
                icon: const Icon(Icons.navigation, size: 18),
                label: const Text('Navigate'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  final String crowd;
  const _LegendRow(this.crowd);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 10,
            height: 10,
            decoration:
                BoxDecoration(color: Crowd.color(crowd), shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(Crowd.label(crowd), style: const TextStyle(fontSize: 11)),
      ]);
}
