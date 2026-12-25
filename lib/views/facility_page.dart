import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../models/facility.dart';
import '../viewmodels/facility_viewmodel.dart';
import 'app_drawer.dart';


class FacilityPage extends StatefulWidget {
  const FacilityPage({super.key});
  @override
  State<FacilityPage> createState() => _FacilityPageState();
}

class _FacilityPageState extends State<FacilityPage> {
  final _map = MapController();

  IconData _icon(String t) {
    switch (t) {
      case 'food_bank': return Icons.volunteer_activism;
      case 'recycling': return Icons.recycling;
      case 'disposal': return Icons.delete_outline;
      default: return Icons.local_shipping;
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FacilityViewModel>();
    final items = vm.items;
    final me = vm.position;
    final center = me != null
        ? LatLng(me.latitude, me.longitude)
        : items.isNotEmpty
        ? LatLng(items.first.lat, items.first.lng)
        : const LatLng(2.3000, 111.8333);

    final mapWidget = FlutterMap(
      mapController: _map,
      options: MapOptions(initialCenter: center, initialZoom: 12),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.shelfwise',
        ),
        MarkerLayer(markers: [
          for (final f in items)
            Marker(
              point: LatLng(f.lat, f.lng), width: 40, height: 40,
              child: Tooltip(message: f.name, child: Icon(Icons.location_on, color: Colors.red.shade700, size: 36)),
            ),
          if (me != null)
            Marker(
              point: LatLng(me.latitude, me.longitude), width: 28, height: 28,
              child: const Icon(Icons.my_location, color: Colors.blue, size: 26),
            ),
        ]),
      ],
    );

    final list = Column(children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(label: const Text('All'), selected: vm.typeFilter == null, onSelected: (_) => vm.setType(null)),
          ),
          for (final e in Facility.typeLabels.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                  label: Text(e.value), selected: vm.typeFilter == e.key, onSelected: (_) => vm.setType(e.key)),
            ),
        ]),
      ),
      if (vm.locationError != null)
        ListTile(
          dense: true,
          leading: const Icon(Icons.location_off, color: Colors.orange),
          title: Text(vm.locationError!),
          trailing: TextButton(onPressed: vm.locate, child: const Text('Retry')),
        ),
      Expanded(
        child: vm.loading
            ? const Center(child: CircularProgressIndicator())
            : items.isEmpty
            ? const Center(child: Text('No facilities found.'))
            : ListView.builder(
          itemCount: items.length,
          itemBuilder: (_, i) {
            final f = items[i];
            return ListTile(
              leading: CircleAvatar(child: Icon(_icon(f.type))),
              title: Text(f.name),
              subtitle: Text('${f.typeLabel}\n${f.address}'),
              isThreeLine: true,
              trailing: f.distanceKm == null ? null : Text('${f.distanceKm!.toStringAsFixed(1)} km'),
              onTap: () => _map.move(LatLng(f.lat, f.lng), 15),
            );
          },
        ),
      ),
    ]);

    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: const Text('Nearby facilities'),
        actions: [IconButton(icon: const Icon(Icons.my_location), tooltip: 'Use my location', onPressed: vm.locate)],
      ),
      body: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 720) {
          return Row(children: [Expanded(flex: 3, child: mapWidget), SizedBox(width: 380, child: list)]);
        }
        return Column(children: [SizedBox(height: 260, child: mapWidget), Expanded(child: list)]);
      }),
    );
  }
}
