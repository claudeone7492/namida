import 'dart:convert';
import 'dart:io';

import 'package:namico_login_manager/namico_login_manager.dart';
import 'package:nampack/reactive/reactive.dart';

import '../class/youtipie_feed/channel_info_item.dart';
import '../class/youtipie_feed/user_channel_info.dart';
import '../src/core/innertube_api.dart';
import '../src/core/renderers.dart';
import '../src/services.dart';

enum YoutiLoginProgress { canceled, failed, differentAccount }

class SessionIdentity {
  const SessionIdentity({required this.info});

  final ChannelInfoItem info;
}

typedef SessionIdentityPicker = Future<SessionIdentity?> Function(List<SessionIdentity> identities);

enum AccountCookiesValidity { invalid }

typedef YoutiLoginProgressCallback = void Function(YoutiLoginProgress progress, [AccountCookiesValidity? cookiesValidity]);

/// Holds the signed-in YouTube session and persists it between launches.
class YoutiAccountManager {
  final signedInAccounts = Rx<Set<UserChannelInfo>>(const {});
  final activeAccountChannel = Rxn<UserChannelInfo>();

  bool canAddMultiAccounts = false;
  bool get canAuthorizeRequests => InnerTubeSession.isSignedIn;

  static const _fileName = 'youtipie_session.json';

  /// File name of the persisted session inside the cache directory.
  static String get sessionFileName => _fileName;

  static Future<UserChannelInfo?> signIn({
    required LoginPageConfiguration pageConfig,
    required YoutiLoginProgressCallback onProgress,
    required bool forceSignIn,
    SessionIdentityPicker? pickIdentity,
  }) async {
    final cookieHeader = await NamicoLoginManager.launchLogin(pageConfig, forceSignIn: forceSignIn);
    if (cookieHeader == null || cookieHeader.isEmpty) {
      onProgress(YoutiLoginProgress.canceled);
      return null;
    }
    InnerTubeSession.adoptCookies(cookieHeader);
    if (!InnerTubeSession.isSignedIn) {
      onProgress(YoutiLoginProgress.failed, AccountCookiesValidity.invalid);
      InnerTubeSession.clear();
      return null;
    }
    final account = await _resolveAccount();
    if (account == null) {
      onProgress(YoutiLoginProgress.failed, AccountCookiesValidity.invalid);
      InnerTubeSession.clear();
      return null;
    }
    await _persist(account);
    onProgress(YoutiLoginProgress.canceled);
    return account;
  }

  static Future<bool> signInAgain(
    UserChannelInfo account, {
    required LoginPageConfiguration pageConfig,
    required YoutiLoginProgressCallback onProgress,
  }) async {
    final result = await signIn(pageConfig: pageConfig, onProgress: onProgress, forceSignIn: true);
    return result != null;
  }

  /// Reads the channel behind the current cookies.
  static Future<UserChannelInfo?> _resolveAccount() async {
    final response = await InnerTubeApi.browse(browseId: 'FEguide', auth: true) ??
        await InnerTubeApi.post('account/account_menu', {}, auth: true);
    if (response == null) return null;
    final channel = ChannelRenderers.info(response);
    if (channel.id.isEmpty) return null;
    InnerTubeSession.accountChannelId = channel.id;
    InnerTubeSession.accountName = channel.title;
    InnerTubeSession.accountAvatarUrl = channel.thumbnails.isEmpty ? null : channel.thumbnails.last.url;
    return UserChannelInfo(
      id: channel.id,
      title: channel.title ?? '',
      thumbnails: channel.thumbnails,
      handler: channel.handler ?? '',
    );
  }

  static Future<void> _persist(UserChannelInfo account) async {
    final directory = CacheManager.directory;
    if (directory == null) return;
    try {
      final file = File('$directory/$_fileName');
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'cookies': InnerTubeSession.cookieHeader,
        'channelId': account.id,
        'name': account.title,
        'avatar': InnerTubeSession.accountAvatarUrl,
        'visitorData': InnerTubeSession.visitorData,
      }));
    } catch (_) {}
  }

  /// Restores a previous session; safe to call on every launch.
  Future<void> restore() async {
    final directory = CacheManager.directory;
    if (directory == null) return;
    try {
      final file = File('$directory/$_fileName');
      if (!await file.exists()) return;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return;
      final cookies = json['cookies'] as String?;
      if (cookies == null || cookies.isEmpty) return;
      InnerTubeSession.adoptCookies(cookies);
      InnerTubeSession.visitorData = json['visitorData'] as String?;
      final channelId = json['channelId'] as String?;
      final name = json['name'] as String?;
      if (channelId == null || name == null) return;
      final account = UserChannelInfo(
        id: channelId,
        title: name,
        thumbnails: const [],
        handler: '',
      );
      signedInAccounts.value = {...signedInAccounts.value, account};
      activeAccountChannel.value = account;
    } catch (_) {}
  }

  bool isSessionExpired(UserChannelInfo account) => !InnerTubeSession.isSignedIn;

  void signOut(UserChannelInfo account) {
    final remaining = signedInAccounts.value.where((item) => item.id != account.id).toSet();
    signedInAccounts.value = remaining;
    if (activeAccountChannel.value?.id == account.id) {
      activeAccountChannel.value = remaining.isEmpty ? null : remaining.first;
    }
    if (remaining.isEmpty) {
      InnerTubeSession.clear();
      _deleteSessionFile();
    }
  }

  void setAccount(UserChannelInfo account) {
    activeAccountChannel.value = account;
    signedInAccounts.value = {...signedInAccounts.value, account};
  }

  void setAnonymous() => activeAccountChannel.value = null;

  static void _deleteSessionFile() {
    final directory = CacheManager.directory;
    if (directory == null) return;
    try {
      File('$directory/$_fileName').deleteSync();
    } catch (_) {}
  }

  void addOnAccountChanged(void Function() listener) => activeAccountChannel.addListener(listener);
  void removeOnAccountChanged(void Function() listener) => activeAccountChannel.removeListener(listener);
}
