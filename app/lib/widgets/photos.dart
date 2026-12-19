import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo.dart';
import '../platform/web_env.dart';
import '../theme/colors.dart';
import 'common.dart';

/// Asks camera or gallery, returns the picked photo (compressed).
Future<PhotoRef?> pickPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined, color: SdColors.teal),
            title: const Text('Take photo'),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined, color: SdColors.teal),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
        ]),
      ),
    ),
  );
  if (source == null) return null;
  try {
    final x = await ImagePicker().pickImage(
        source: source, maxWidth: 1600, imageQuality: 75);
    if (x == null) return null;
    return PhotoRef(bytes: await x.readAsBytes());
  } catch (e) {
    if (context.mounted) showError(context, 'Could not open the camera: $e');
    return null;
  }
}

/// Shows a photo from bytes or a URL. Mock URLs show a neutral placeholder.
class PhotoThumb extends StatelessWidget {
  const PhotoThumb(this.photo,
      {super.key, this.height = 110, this.label, this.width});
  final PhotoRef? photo;
  final double height;
  final double? width;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = photo;
    Widget img;
    if (p?.bytes != null) {
      img = Image.memory(p!.bytes!, fit: BoxFit.cover);
    } else if (p?.url != null && p!.url!.startsWith('http')) {
      img = Image.network(WebEnv.mediaUrl(p.url!), fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _placeholder());
    } else {
      img = _placeholder();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: height,
        width: width ?? double.infinity,
        child: Stack(fit: StackFit.expand, children: [
          img,
          if (label != null)
            Positioned(
              left: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8)),
                child: Text(label!,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _placeholder() => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFDCEAE7), Color(0xFFC9DEDA)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Icon(Icons.image_outlined, color: SdColors.muted, size: 30),
      );
}

/// Big tappable box to take a required photo.
class PhotoSlot extends StatelessWidget {
  const PhotoSlot({
    super.key,
    required this.title,
    required this.hint,
    required this.photo,
    required this.onChanged,
    this.compact = false,
  });

  final String title;
  final String hint;
  final PhotoRef? photo;
  final ValueChanged<PhotoRef> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Future<void> pick() async {
      final p = await pickPhoto(context);
      if (p != null) onChanged(p);
    }

    if (photo != null) {
      return Stack(children: [
        PhotoThumb(photo, height: compact ? 110 : 170, label: title),
        Positioned(
          right: 8,
          top: 8,
          child: Material(
            color: Colors.white,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: pick,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Text('Retake',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, color: SdColors.teal)),
              ),
            ),
          ),
        ),
      ]);
    }
    return SdCard(
      onTap: pick,
      borderColor: SdColors.teal.withValues(alpha: 0.35),
      color: SdColors.aquaSoft.withValues(alpha: 0.5),
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 16 : 26),
      child: Row(children: [
        const IconTile(Icons.photo_camera_outlined, bg: Colors.white),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            const SizedBox(height: 2),
            Text(hint, style: const TextStyle(color: SdColors.muted, fontSize: 13)),
          ]),
        ),
        const Icon(Icons.add_circle_outline, color: SdColors.teal),
      ]),
    );
  }
}

/// Upload row used in partner sign-up: title, hint, Uploaded / Upload.
class DocRow extends StatelessWidget {
  const DocRow(
      {super.key,
      required this.title,
      required this.hint,
      required this.photo,
      required this.onChanged});
  final String title;
  final String hint;
  final PhotoRef? photo;
  final ValueChanged<PhotoRef> onChanged;

  @override
  Widget build(BuildContext context) {
    final done = photo != null;
    return InkWell(
      onTap: () async {
        final p = await pickPhoto(context);
        if (p != null) onChanged(p);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(children: [
          IconTile(done ? Icons.check_rounded : Icons.upload_file_outlined,
              bg: done ? SdColors.limeSoft : SdColors.bg,
              fg: done ? SdColors.teal : SdColors.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(hint,
                  style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
            ]),
          ),
          done ? Badge2('Uploaded') : Badge2.muted('Upload'),
        ]),
      ),
    );
  }
}
