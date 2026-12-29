import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../services/location_service.dart';

/// Lets the user drop a pin; pops with the chosen [LatLng].
class MapPickerScreen extends StatefulWidget {
  final LatLng? initial;
  final String title;
  const MapPickerScreen({super.key, this.initial, this.title = 'Pick Stall Location'});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  late final LatLng _center = widget.initial ??
      LatLng(LocationService.instance.lat, LocationService.instance.lng);
  LatLng? _picked;

  @override
  void initState() {
    super.initState();
    _picked = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(children: [
        GoogleMap(
          initialCameraPosition: CameraPosition(target: _center, zoom: 16),
          myLocationEnabled: true,
          myLocationButtonEnabled: true,
          zoomControlsEnabled: true,
          onTap: (p) => setState(() => _picked = p),
          markers: {
            if (_picked != null)
              Marker(
                markerId: const MarkerId('picked'),
                position: _picked!,
                infoWindow: const InfoWindow(title: 'Drop a pin here'),
                icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
              ),
          },
        ),
        Positioned(
          top: 12,
          left: 16,
          right: 16,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
            ),
            child: Text(
              _picked == null
                  ? 'Tap on the map to drop a pin'
                  : '📍 ${_picked!.latitude.toStringAsFixed(5)}, ${_picked!.longitude.toStringAsFixed(5)}',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton(
            onPressed: _picked == null ? null : () => Navigator.pop(context, _picked),
            child: const Text('Confirm Location'),
          ),
        ),
      ),
    );
  }
}
