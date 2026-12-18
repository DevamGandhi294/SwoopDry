import 'dart:typed_data';

/// A photo the app took or received. Before upload it has [bytes]; after
/// upload (or when it comes from the backend) it has a [url].
class PhotoRef {
  const PhotoRef({this.url, this.bytes});
  final String? url;
  final Uint8List? bytes;

  bool get isEmpty => url == null && bytes == null;

  factory PhotoRef.fromJson(dynamic j) => PhotoRef(url: j as String?);
  String? toJson() => url;
}
