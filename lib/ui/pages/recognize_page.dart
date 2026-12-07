import 'package:flutter/material.dart';

import '../../class/acoustic_recognition.dart';
import '../../class/features/boss_features.dart';

/// Lists what the acoustic index believes a sample is. The caller supplies the
/// matches, so the page works from the indexer, an import, or a test.
class RecognizePage extends StatelessWidget {
  const RecognizePage({super.key, required this.matches, this.sampleLabel = 'sample'});

  final List<RecognitionMatch> matches;
  final String sampleLabel;

  static Future<void> show(BuildContext context, {required List<RecognitionMatch> matches, String sampleLabel = 'sample'}) {
    return Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RecognizePage(matches: matches, sampleLabel: sampleLabel),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recognition')),
      body: matches.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Nothing in the library matches $sampleLabel.', textAlign: TextAlign.center),
              ),
            )
          : ListView.separated(
              itemCount: matches.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final match = matches[index];
                return ListTile(
                  leading: CircleAvatar(child: Text('${index + 1}')),
                  title: Text(match.id),
                  subtitle: Text('${(match.score * 100).toStringAsFixed(1)}% match'),
                  trailing: LinearProgressIndicator(value: match.score.clamp(0.0, 1.0), minHeight: 4),
                );
              },
            ),
    );
  }
}

/// Opens the page, or explains the miss inline when there is nothing to show.
Future<void> showRecognition(BuildContext context, {required List<RecognitionMatch> matches, String sampleLabel = 'sample'}) {
  if (matches.isEmpty) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('No match for $sampleLabel')));
    return Future.value();
  }
  return RecognizePage.show(context, matches: matches, sampleLabel: sampleLabel);
}

/// Scores a sample against the shared index.
List<RecognitionMatch> matchAgainstLibrary(dynamic sample, {double threshold = 0.72}) =>
    BossFeatures.recognition.query(sample, threshold: threshold);
