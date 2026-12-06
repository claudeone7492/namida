import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:namida/core/branding.dart';

enum KoraVerificationStatus { success, pending, failed }

class KoraVerificationResult {
  const KoraVerificationResult(this.status, [this.message]);

  final KoraVerificationStatus status;
  final String? message;
}

/// Confirms a Korapay charge with the merchant API instead of waiting for a
/// webhook. The app calls this after the hosted checkout reports success, so a
/// forged JavaScript callback cannot mark an unpaid order as paid.
///
/// The secret key is a build-time define because this project has no backend.
/// If you deploy one, point [Branding.koraApiBaseUrl] at a proxy that holds the
/// secret and returns the same charge payload.
class KoraVerification {
  const KoraVerification._();

  static Future<KoraVerificationResult> verify(
    String reference, {
    int? expectedAmount,
    String? currency,
  }) async {
    final secret = Branding.koraActiveSecretKey;
    if (secret.isEmpty) {
      return const KoraVerificationResult(
        KoraVerificationStatus.failed,
        Branding.koraVerificationNotConfigured,
      );
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final base = Branding.koraApiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
      final uri = Uri.parse('$base/charges/${Uri.encodeComponent(reference)}');
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 12));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $secret');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');

      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      final decoded = body.isEmpty ? null : jsonDecode(body);
      final data = decoded is Map ? decoded['data'] : null;
      final status = data is Map
          ? data['status']?.toString().trim().toLowerCase()
          : null;
      final message =
          (data is Map ? data['message'] : null)?.toString() ??
          (decoded is Map ? decoded['message'] : null)?.toString();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return KoraVerificationResult(
          KoraVerificationStatus.failed,
          message ?? 'Verification returned HTTP ${response.statusCode}.',
        );
      }

      if (expectedAmount != null) {
        final amount = data is Map
            ? num.tryParse(data['amount']?.toString() ?? '')
            : null;
        if (amount == null || amount.round() != expectedAmount) {
          return const KoraVerificationResult(
            KoraVerificationStatus.failed,
            'The confirmed charge amount did not match the requested amount.',
          );
        }
      }
      if (currency != null && currency.isNotEmpty) {
        final chargeCurrency = data is Map
            ? data['currency']?.toString()
            : null;
        if (chargeCurrency == null ||
            chargeCurrency.toUpperCase() != currency.toUpperCase()) {
          return const KoraVerificationResult(
            KoraVerificationStatus.failed,
            'The confirmed charge currency did not match.',
          );
        }
      }

      switch (status) {
        case 'success':
        case 'successful':
        case 'completed':
        case 'paid':
          return const KoraVerificationResult(KoraVerificationStatus.success);
        case 'pending':
        case 'processing':
        case 'in_progress':
        case 'ongoing':
        case 'awaiting_payment':
          return const KoraVerificationResult(KoraVerificationStatus.pending);
        case null:
          return KoraVerificationResult(
            KoraVerificationStatus.failed,
            message ?? Branding.koraVerificationFailed,
          );
        default:
          return KoraVerificationResult(
            KoraVerificationStatus.failed,
            message ?? 'Payment status: $status',
          );
      }
    } on TimeoutException {
      return const KoraVerificationResult(
        KoraVerificationStatus.pending,
        'Verification timed out. Check your connection and retry.',
      );
    } on SocketException {
      return const KoraVerificationResult(
        KoraVerificationStatus.pending,
        'Verification could not reach Kora. Check your connection and retry.',
      );
    } catch (e) {
      return KoraVerificationResult(
        KoraVerificationStatus.failed,
        e.toString(),
      );
    } finally {
      client.close(force: true);
    }
  }
}
