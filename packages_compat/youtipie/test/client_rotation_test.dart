import "package:flutter_test/flutter_test.dart";
import "package:youtipie/youtipie.dart";

void main() {
  test("catalog rotation resolves", () async {
    final streams = await InnerTubePlayer.resolve("dQw4w9WgXcQ");
    // ignore: avoid_print
    print("RESOLVED client=${streams.client.name} audio=${streams.audio.length} video=${streams.video.length} status=${streams.playability.status}");
    // ignore: avoid_print
    print("HEALTH ${ClientHealth.describe()}");
    expect(streams.hasStreams, isTrue);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test("content kind ordering", () {
    for (final kind in VideoContentKind.values) {
      final order = ClientHealth.order(preferredNames: ClientSelection.preferredNames(kind));
      // ignore: avoid_print
      print("ORDER ${kind.name}: ${order.take(4).map((c) => c.name).join(" > ")}");
      expect(order.first.name, ClientSelection.preferredNames(kind).first);
    }
  });
}
