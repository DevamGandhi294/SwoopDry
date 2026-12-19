import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/photos.dart';
import 'booking_flow.dart';
import 'pickup_screen.dart';

/// 09 · Two photos: all clothes spread out + packed box/bag showing its size.
class PhotosScreen extends StatelessWidget {
  const PhotosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final d = context.watch<BookingDraft>();
    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          const StepHeader(
            step: 2,
            title: 'Photos of your clothes',
            subtitle: 'Two photos help the laundry check your count and help us book the right size ride.',
          ),
          const Overline('Photo 1 · all clothes'),
          const SizedBox(height: 8),
          PhotoSlot(
            title: 'All clothes',
            hint: 'Spread them out, one layer',
            photo: d.clothesPhoto,
            onChanged: (p) => d.setPhotos(clothes: p),
          ),
          const SizedBox(height: 18),
          const Overline('Photo 2 · packed box or bag'),
          const SizedBox(height: 8),
          PhotoSlot(
            title: 'Packed box or bag',
            hint: 'Show how big it is, next to a door',
            photo: d.packedPhoto,
            onChanged: (p) => d.setPhotos(packed: p),
          ),
          const SizedBox(height: 18),
          SdCard(
            color: SdColors.limeSoft,
            borderColor: null,
            child: const Row(children: [
              Icon(Icons.edit_note, color: SdColors.teal),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  "You'll get an order ID after paying. Write it on the box or bag: "
                  'the rider and the laundry match your order by it.',
                  style: TextStyle(height: 1.4),
                ),
              ),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(children: [
        FilledButton(
          onPressed: d.hasPhotos
              ? () async {
                  final nav = Navigator.of(context);
                  if (!await ensureReadyToBook(context, d)) return;
                  nav.push(MaterialPageRoute(
                      builder: (_) => ChangeNotifierProvider.value(
                          value: d, child: const PickupScreen())));
                }
              : null,
          child: Text(context.select<Session, bool>((s) => s.user == null)
              ? 'Next: log in & pickup time'
              : 'Next: pickup time'),
        ),
      ]),
    );
  }
}
