import "package:logging/logging.dart";
import "package:youtube_explode_dart/youtube_explode_dart.dart";

Future<void> main(List<String> args) async {
  Logger.root.level = Level.WARNING;
  Logger.root.onRecord.listen((r) => print("[${r.level.name}] ${r.message}"));
  final yt = YoutubeExplode();
  final q = args.isEmpty ? "bossblingzs" : args.first;
  try {
    final results = await yt.search.search(q);
    print("SEARCH ok: ${results.length}");
    for (final r in results.take(3)) {
      print("  - ${r.id} | ${r.title} | ${r.thumbnails.highResUrl}");
    }
    final id = args.length > 1 ? args[1] : results.first.id.value;
    final manifest = await yt.videos.streams.getManifest(id, requireWatchPage: false);
    print("MANIFEST ok for $id: audio=${manifest.audioOnly.length} video=${manifest.videoOnly.length} muxed=${manifest.muxed.length} hls=${manifest.hls.length}");
    if (manifest.audioOnly.isNotEmpty) print("  audio url: ${manifest.audioOnly.first.url}".substring(0, 120));
  } catch (e, s) {
    print("FAILED: $e");
    print(s.toString().split("\n").take(6).join("\n"));
  } finally {
    yt.close();
  }
}
