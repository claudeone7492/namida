import 'dart:convert';
import 'dart:io';

import 'package:rhttp/rhttp.dart' show ProxySettings;
// The concrete variants are not re-exported, and they are the only way to read
// the proxy list back out of a [ProxySettings].
import 'package:rhttp/src/model/settings.dart' show CustomProxyList, StaticProxy;

/// Which value a PO token is bound to. Mirrors the vendored Metrolist model.
enum PoTokenBinding { videoId, visitorData }

/// One InnerTube client identity, ported from Metrolist's `innertubex`
/// (`models/YouTubeClient.kt`). Profiles that only differ by version, by
/// embedded mode or by SABR transport are kept separate: they fail
/// independently, and the health tracker keys on [id].
class InnerTubeClient {
  const InnerTubeClient({
    required this.name,
    required this.nameId,
    required this.version,
    required this.userAgent,
    this.profileId,
    this.osName,
    this.osVersion,
    this.deviceMake,
    this.deviceModel,
    this.androidSdkVersion,
    this.platform,
    this.buildId,
    this.cronetVersion,
    this.packageName,
    this.friendlyName,
    this.loginSupported = false,
    this.loginRequired = false,
    this.useSignatureTimestamp = false,
    this.isEmbedded = false,
    this.useWebPoTokens = false,
    this.requirePoToken = false,
    this.poTokenBinding = PoTokenBinding.videoId,
    this.includeUserAgentInContext = false,
    this.useSabr = false,
    this.useMusicPlayerEndpoint = false,
    this.skipPlayerResponseValidation = false,
    this.extra = const {},
  });

  /// Catalog key; falls back to the wire client name for hand-written entries.
  final String? profileId;
  final String name, nameId, version, userAgent;
  final String? osName, osVersion, deviceMake, deviceModel, androidSdkVersion;
  final String? platform, buildId, cronetVersion, packageName, friendlyName;

  final bool loginSupported, loginRequired, useSignatureTimestamp, isEmbedded;
  final bool useWebPoTokens, requirePoToken, includeUserAgentInContext, useSabr;
  final bool useMusicPlayerEndpoint, skipPlayerResponseValidation;
  final PoTokenBinding poTokenBinding;

  /// Extra context fields not covered by the typed columns.
  final Map<String, Object> extra;

  String get id => profileId ?? name;

  String get label => (friendlyName ?? name).toLowerCase();

  Map<String, Object?> contextClient() => {
    'clientName': name,
    'clientVersion': version,
    // Sent for every profile: with the UA in the context YouTube hands back
    // direct URLs, without it the same profile returns 29 ciphered formats.
    'userAgent': userAgent,
    if (osName != null) 'osName': osName,
    if (osVersion != null) 'osVersion': osVersion,
    if (deviceMake != null) 'deviceMake': deviceMake,
    if (deviceModel != null) 'deviceModel': deviceModel,
    if (androidSdkVersion != null) 'androidSdkVersion': int.tryParse(androidSdkVersion!) ?? androidSdkVersion,
    if (platform != null) 'platform': platform,
    if (buildId != null) 'buildId': buildId,
    if (cronetVersion != null) 'cronetVersion': cronetVersion,
    if (packageName != null) 'androidPackageName': packageName,
    'hl': 'en',
    'gl': 'US',
    'timeZone': 'UTC',
    'utcOffsetMinutes': 0,
    ...extra,
  };

  @override
  String toString() => 'InnerTubeClient($id: $name $version)';
}

/// Full Metrolist client catalog: 38 profiles across 24 distinct
/// name/version pairs. Order is the vendored declaration order; runtime
/// ordering comes from [ClientSelection] plus [ClientHealth].
const innerTubeClients = <InnerTubeClient>[
  InnerTubeClient(
    profileId: 'WEB_REMIX',
    name: 'WEB_REMIX',
    nameId: '67',
    version: '1.20261130.07.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
  ),
  InnerTubeClient(
    profileId: 'WEB_CREATOR',
    name: 'WEB_CREATOR',
    nameId: '62',
    version: '1.20260708.06.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
    loginSupported: true,
    loginRequired: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
  ),
  InnerTubeClient(
    profileId: 'TVHTML5',
    name: 'TVHTML5',
    nameId: '7',
    version: '7.20260707.07.00',
    userAgent: 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'VISIONOS',
    name: 'VISIONOS',
    nameId: '101',
    version: '1.02',
    userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
    osName: 'visionOS',
    osVersion: '26.5.23O471',
    deviceMake: 'Apple',
    deviceModel: 'RealityDevice17,1',
    friendlyName: 'visionOS',
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'VISIONOS_0_1',
    name: 'VISIONOS',
    nameId: '101',
    version: '0.1',
    userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15',
    osName: 'VISION_OS',
    osVersion: '1.3',
    deviceMake: 'Apple',
    deviceModel: 'RealityDevice14,1',
    platform: 'MOBILE',
    friendlyName: 'visionOS 0.1',
    useMusicPlayerEndpoint: true,
    skipPlayerResponseValidation: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_VR_1_65_10',
    name: 'ANDROID_VR',
    nameId: '28',
    version: '1.65.10',
    userAgent: 'com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
    osName: 'Android',
    osVersion: '12L',
    deviceMake: 'Oculus',
    deviceModel: 'Quest 3',
    androidSdkVersion: '32',
    friendlyName: 'Android VR 1.65',
    includeUserAgentInContext: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_VR_NO_AUTH',
    name: 'ANDROID_VR',
    nameId: '28',
    version: '1.61.48',
    userAgent: 'com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12; en_US; Oculus Quest 3; Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)',
    includeUserAgentInContext: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_VR_1_61_48',
    name: 'ANDROID_VR',
    nameId: '28',
    version: '1.61.48',
    userAgent: 'com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)',
    osName: 'Android',
    osVersion: '12',
    deviceMake: 'Oculus',
    deviceModel: 'Quest 3',
    androidSdkVersion: '32',
    buildId: 'SQ3A.220605.009.A1',
    cronetVersion: '132.0.6808.3',
    packageName: 'com.google.android.apps.youtube.vr.oculus',
    friendlyName: 'Android VR 1.61',
    includeUserAgentInContext: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_VR_1_43_32',
    name: 'ANDROID_VR',
    nameId: '28',
    version: '1.43.32',
    userAgent: 'com.google.android.apps.youtube.vr.oculus/1.43.32 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/107.0.5284.2)',
    osName: 'Android',
    osVersion: '12',
    deviceMake: 'Oculus',
    deviceModel: 'Quest 3',
    androidSdkVersion: '32',
    buildId: 'SQ3A.220605.009.A1',
    cronetVersion: '107.0.5284.2',
    packageName: 'com.google.android.apps.youtube.vr.oculus',
    friendlyName: 'Android VR 1.43',
    includeUserAgentInContext: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'TVHTML5_SIMPLY',
    name: 'TVHTML5_SIMPLY',
    nameId: '75',
    version: '1.0',
    userAgent: 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)',
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    requirePoToken: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
    name: 'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
    nameId: '85',
    version: '2.0',
    userAgent: 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)',
    friendlyName: 'TVHTML5 Simply Embedded',
    useSignatureTimestamp: true,
    isEmbedded: true,
    useWebPoTokens: true,
    requirePoToken: true,
  ),
  InnerTubeClient(
    profileId: 'WEB',
    name: 'WEB',
    nameId: '1',
    version: '2.20261203.03.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
  ),
  InnerTubeClient(
    profileId: 'WEB_SAFARI',
    name: 'WEB',
    nameId: '1',
    version: '2.20260708.00.00',
    userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.5 Safari/605.1.15,gzip(gfe)',
    friendlyName: 'Web Safari',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
  ),
  InnerTubeClient(
    profileId: 'MWEB',
    name: 'MWEB',
    nameId: '2',
    version: '2.20260708.05.00',
    userAgent: 'Mozilla/5.0 (iPad; CPU OS 16_7_10 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1,gzip(gfe)',
    friendlyName: 'Mobile Web',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'WEB_EMBEDDED_PLAYER',
    name: 'WEB_EMBEDDED_PLAYER',
    nameId: '56',
    version: '2.20260708.00.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
    friendlyName: 'Web Embedded',
    loginSupported: true,
    useSignatureTimestamp: true,
    isEmbedded: true,
  ),
  InnerTubeClient(
    profileId: 'IOS',
    name: 'IOS',
    nameId: '5',
    version: '21.26.4',
    userAgent: 'com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
    osName: 'iPhone',
    osVersion: '18.3.2.22D82',
    deviceMake: 'Apple',
    deviceModel: 'iPhone16,2',
    friendlyName: 'iOS',
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'IPADOS',
    name: 'IOS',
    nameId: '5',
    version: '21.26.4',
    userAgent: 'com.google.ios.youtube/21.26.4 (iPad7,6; U; CPU iPadOS 17_7_10 like Mac OS X; en-US)',
    osName: 'iPadOS',
    osVersion: '17.7.10.21H450',
    deviceMake: 'Apple',
    deviceModel: 'iPad7,6',
    friendlyName: 'iPadOS',
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'WEB_KIDS',
    name: 'WEB_KIDS',
    nameId: '76',
    version: '2.20260205.00.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
    friendlyName: 'Web Kids',
    useSignatureTimestamp: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_MUSIC',
    name: 'ANDROID_MUSIC',
    nameId: '21',
    version: '5.34.51',
    userAgent: 'com.google.android.apps.youtube.music/5.34.51 (Linux; U; Android 11) gzip',
    osName: 'Android',
    osVersion: '11',
    androidSdkVersion: '30',
    friendlyName: 'Android Music',
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_CREATOR',
    name: 'ANDROID_CREATOR',
    nameId: '14',
    version: '25.03.101',
    userAgent: 'com.google.android.apps.youtube.creator/25.03.101 (Linux; U; Android 15; en_US; Pixel 9 Pro Fold; Build/AP3A.241005.015.A2; Cronet/132.0.6779.0)',
    osName: 'Android',
    osVersion: '15',
    deviceMake: 'Google',
    deviceModel: 'Pixel 9 Pro Fold',
    androidSdkVersion: '35',
    buildId: 'AP3A.241005.015.A2',
    cronetVersion: '132.0.6779.0',
    packageName: 'com.google.android.apps.youtube.creator',
    friendlyName: 'Android Studio',
    loginSupported: true,
    loginRequired: true,
    useSignatureTimestamp: true,
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID',
    name: 'ANDROID',
    nameId: '3',
    version: '21.26.364',
    userAgent: 'com.google.android.youtube/21.26.364 (Linux; U; Android 11) gzip',
    osName: 'Android',
    osVersion: '11',
    androidSdkVersion: '30',
    friendlyName: 'Android',
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_SABR',
    name: 'ANDROID',
    nameId: '3',
    version: '21.26.364',
    userAgent: 'com.google.android.youtube/21.26.364 (Linux; U; Android 11) gzip',
    osName: 'Android',
    osVersion: '11',
    androidSdkVersion: '30',
    friendlyName: 'Android SABR',
    includeUserAgentInContext: true,
    useSabr: true,
  ),
  InnerTubeClient(
    profileId: 'WEB_REMIX_SABR',
    name: 'WEB_REMIX',
    nameId: '67',
    version: '1.20260707.12.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
    friendlyName: 'Web Remix SABR',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    requirePoToken: true,
    useSabr: true,
  ),
  InnerTubeClient(
    profileId: 'ANDROID_VR_SABR',
    name: 'ANDROID_VR',
    nameId: '28',
    version: '1.65.10',
    userAgent: 'com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
    osName: 'Android',
    osVersion: '12L',
    deviceMake: 'Oculus',
    deviceModel: 'Quest 3',
    androidSdkVersion: '32',
    friendlyName: 'Android VR SABR',
    includeUserAgentInContext: true,
    useSabr: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'VISIONOS_SABR',
    name: 'VISIONOS',
    nameId: '101',
    version: '1.02',
    userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
    osName: 'visionOS',
    osVersion: '26.5.23O471',
    deviceMake: 'Apple',
    deviceModel: 'RealityDevice17,1',
    friendlyName: 'visionOS SABR',
    useSabr: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'TVHTML5_SIMPLY_SABR',
    name: 'TVHTML5_SIMPLY',
    nameId: '75',
    version: '1.0',
    userAgent: 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)',
    friendlyName: 'TV HTML5 Simply SABR',
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    requirePoToken: true,
    useSabr: true,
    useMusicPlayerEndpoint: true,
  ),
  InnerTubeClient(
    profileId: 'WEB_SABR',
    name: 'WEB',
    nameId: '1',
    version: '2.20260708.00.00',
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0',
    friendlyName: 'Web SABR',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    useSabr: true,
  ),
  InnerTubeClient(
    profileId: 'WEB_SAFARI_SABR',
    name: 'WEB',
    nameId: '1',
    version: '2.20260708.00.00',
    userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.5 Safari/605.1.15,gzip(gfe)',
    friendlyName: 'Web Safari SABR',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    useSabr: true,
  ),
  InnerTubeClient(
    profileId: 'MWEB_SABR',
    name: 'MWEB',
    nameId: '2',
    version: '2.20260708.05.00',
    userAgent: 'Mozilla/5.0 (iPad; CPU OS 16_7_10 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1,gzip(gfe)',
    friendlyName: 'Mobile Web SABR',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    includeUserAgentInContext: true,
    useSabr: true,
  ),
  InnerTubeClient(
    profileId: 'TVHTML5_SABR',
    name: 'TVHTML5',
    nameId: '7',
    version: '7.20260707.07.00',
    userAgent: 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/25.lts.30.1034943-gold (unlike Gecko), Unknown_TV_Unknown_0/Unknown (Unknown, Unknown)',
    friendlyName: 'TV HTML5 SABR',
    loginSupported: true,
    useSignatureTimestamp: true,
    useWebPoTokens: true,
    includeUserAgentInContext: true,
    useSabr: true,
  ),
  InnerTubeClient(
    profileId: 'IOS_SABR',
    name: 'IOS',
    nameId: '5',
    version: '21.26.4',
    userAgent: 'com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
    osName: 'iPhone',
    osVersion: '18.3.2.22D82',
    deviceMake: 'Apple',
    deviceModel: 'iPhone16,2',
    friendlyName: 'iOS SABR',
    includeUserAgentInContext: true,
    useSabr: true,
  ),
  InnerTubeClient(
    profileId: 'TVHTML5_DOWNGRADED',
    name: 'TVHTML5',
    nameId: '7',
    version: '5.20260707',
    userAgent: 'Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version',
    friendlyName: 'TV HTML5 Downgraded',
    loginSupported: true,
    useSignatureTimestamp: true,
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'TVHTML5_SAMSUNG',
    name: 'TVHTML5',
    nameId: '7',
    version: '5.20260707',
    userAgent: 'Mozilla/5.0 (SMART-TV; Linux; Tizen 2.4.0) AppleWebKit/538.1 (KHTML, like Gecko) Version/2.4.0 TV Safari/538.1',
    osName: 'Tizen',
    osVersion: '2.4.0',
    deviceMake: 'Samsung',
    deviceModel: 'UKS9800',
    friendlyName: 'TV HTML5 Samsung',
    loginSupported: true,
    useSignatureTimestamp: true,
    includeUserAgentInContext: true,
  ),
  InnerTubeClient(
    profileId: 'IOS_MUSIC',
    name: 'IOS_MUSIC',
    nameId: '26',
    version: '7.27.0',
    userAgent: 'com.google.ios.youtubemusic/7.27.0 (iPhone16,2; U; CPU iOS 18_1_0 like Mac OS X;)',
    osName: 'iPhone',
    osVersion: '18.1.0.22B83',
    deviceMake: 'Apple',
    deviceModel: 'iPhone16,2',
    platform: 'MOBILE',
    friendlyName: 'iOS Music probe',
  ),
  InnerTubeClient(
    profileId: 'ANDROID_KIDS',
    name: 'ANDROID_KIDS',
    nameId: '18',
    version: '7.36.1',
    userAgent: 'com.google.android.apps.youtube.kids/7.36.1 (Linux; U; Android 11) gzip',
    osName: 'Android',
    osVersion: '11',
    androidSdkVersion: '30',
    friendlyName: 'Android Kids probe',
  ),
  InnerTubeClient(
    profileId: 'ANDROID_PRODUCER',
    name: 'ANDROID_PRODUCER',
    nameId: '91',
    version: '0.111.1',
    userAgent: 'com.google.android.apps.youtube.producer/0.111.1 (Linux; U; Android 11) gzip',
    osName: 'Android',
    osVersion: '11',
    androidSdkVersion: '30',
    friendlyName: 'Android Producer probe',
  ),
  InnerTubeClient(
    profileId: 'IOS_PRODUCER',
    name: 'IOS_PRODUCER',
    nameId: '92',
    version: '0.10',
    userAgent: 'com.google.ios.youtubeproducer/0.10 (iPhone16,2; U; CPU iOS 18_6_2 like Mac OS X;)',
    osName: 'iPhone',
    osVersion: '18.6.2.22G100',
    deviceMake: 'Apple',
    deviceModel: 'iPhone16,2',
    friendlyName: 'iOS Producer progressive',
  ),
  InnerTubeClient(
    profileId: 'MEDIA_CONNECT_FRONTEND',
    name: 'MEDIA_CONNECT_FRONTEND',
    nameId: '95',
    version: '0.1',
    userAgent: 'Mozilla/5.0',
    friendlyName: 'Media Connect probe',
  ),
];

/// What kind of content is being resolved. The starting client matters: a
/// music track answers on WEB_REMIX while the same video may be bot-checked on
/// WEB, and live streams prefer the TV profile.
enum VideoContentKind { general, music, live, shorts, embedded }

abstract final class ClientSelection {
  static VideoContentKind infer({bool isMusic = false, bool isLive = false, bool isEmbedded = false}) {
    if (isEmbedded) return VideoContentKind.embedded;
    if (isLive) return VideoContentKind.live;
    if (isMusic) return VideoContentKind.music;
    return VideoContentKind.general;
  }

  /// Ordering comes from a live probe of all 38 profiles: everything listed
  /// before the TV/WEB entries answered with streams from a datacenter IP.
  static List<String> preferredNames(VideoContentKind kind) => switch (kind) {
        VideoContentKind.general => [
            'ANDROID',
            'ANDROID_VR_1_65_10',
            'VISIONOS',
            'IOS',
            'IPADOS',
            'ANDROID_VR_1_61_48',
            'ANDROID_VR_1_43_32',
            'VISIONOS_0_1',
            'ANDROID_KIDS',
            'IOS_PRODUCER',
            'TVHTML5',
            'WEB',
          ],
        VideoContentKind.music => [
            'ANDROID',
            'ANDROID_VR_1_65_10',
            'VISIONOS',
            'IOS',
            'WEB_REMIX',
            'ANDROID_MUSIC',
            'IOS_MUSIC',
            'WEB',
          ],
        VideoContentKind.live => [
            'ANDROID',
            'IOS',
            'ANDROID_VR_1_65_10',
            'VISIONOS',
            'IPADOS',
            'TVHTML5',
            'WEB',
          ],
        VideoContentKind.shorts => [
            'ANDROID',
            'ANDROID_VR_1_65_10',
            'VISIONOS',
            'IOS',
            'WEB',
          ],
        VideoContentKind.embedded => [
            'WEB_EMBEDDED_PLAYER',
            'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
            'ANDROID',
            'ANDROID_VR_1_65_10',
            'VISIONOS',
            'WEB',
          ],
      };
}

enum PlayabilityFailure {
  none,
  botCheck,
  ageRestricted,
  loginRequired,
  unavailable,
  geoBlocked,
  rateLimited,
  unsupported,
  unknown,
}

class PlayabilityStatus {
  const PlayabilityStatus(this.status, this.failure, [this.reason]);

  final String status;
  final PlayabilityFailure failure;
  final String? reason;

  bool get isOk => status == 'OK';
  bool get isRetryable =>
      failure == PlayabilityFailure.botCheck || failure == PlayabilityFailure.rateLimited || failure == PlayabilityFailure.unknown;

  static const ok = PlayabilityStatus('OK', PlayabilityFailure.none);

  static PlayabilityStatus fromJson(Object? raw) {
    if (raw is! Map) return const PlayabilityStatus('MISSING', PlayabilityFailure.unknown, 'no playabilityStatus');
    final status = '${raw['status'] ?? 'UNKNOWN'}';
    final reason = raw['reason'] as String?;
    final text = '${reason ?? ''} ${_messageText(raw['messages'])}'.toLowerCase();
    return PlayabilityStatus(status, status == 'OK' ? PlayabilityFailure.none : _classify(text), reason);
  }

  static PlayabilityFailure _classify(String text) {
    if (text.contains('not a bot') || text.contains('unusual traffic') || text.contains('automated queries')) {
      return PlayabilityFailure.botCheck;
    }
    if (text.contains('confirm your age') || text.contains('age-restricted') || text.contains('inappropriate for some users')) {
      return PlayabilityFailure.ageRestricted;
    }
    if (text.contains('sign in') || text.contains('members-only') || text.contains('paid')) {
      return PlayabilityFailure.loginRequired;
    }
    if (text.contains('country') || text.contains('region')) return PlayabilityFailure.geoBlocked;
    if (text.contains('rate') || text.contains('too many')) return PlayabilityFailure.rateLimited;
    if (text.contains('no longer available') ||
        text.contains('removed') ||
        text.contains('private') ||
        text.contains('unavailable') ||
        text.contains('does not exist')) {
      return PlayabilityFailure.unavailable;
    }
    if (text.contains('unsupported') || text.contains('no longer supported')) return PlayabilityFailure.unsupported;
    return PlayabilityFailure.unknown;
  }

  static String _messageText(Object? messages) {
    if (messages is! List) return '';
    final buffer = StringBuffer();
    for (final entry in messages) {
      if (entry is Map) {
        final text = entry['text'];
        if (text is String) buffer.write(' $text');
      }
    }
    return buffer.toString();
  }
}

class InnerTubeResponse {
  const InnerTubeResponse(this.statusCode, this.json, [this.error]);

  final int statusCode;
  final Object? json;
  final String? error;

  bool get isOk => statusCode == 200 && json is Map;
}

/// Minimal JSON transport shared by the metadata and player resolvers.
/// Supplies a PO token for a given video/client pair. YouTube attaches these
/// to prove the request came from a real client; they are minted by running
/// BotGuard's VM, which needs a JS engine.
typedef PoTokenProvider = Future<String?> Function(String videoId, InnerTubeClient client);

class InnerTubeHttp {
  InnerTubeHttp._();

  static const defaultTimeout = Duration(seconds: 9);

  /// Visitor id YouTube hands out on the first response. Reusing it keeps the
  /// session consistent, which measurably reduces bot challenges.
  static String? visitorData;

  /// Installed by the app once it can mint PO tokens.
  static PoTokenProvider? poTokenProvider;

  /// Applied to every request the backend makes, set from `YoutiPie.setProxySettings`.
  static ProxySettings? proxy;

  static HttpClient _client(Duration timeout) {
    final http = HttpClient()..connectionTimeout = timeout;
    final settings = proxy;
    if (settings is CustomProxyList) {
      for (final entry in settings.proxies) {
        if (entry is! StaticProxy) continue;
        final url = entry.url;
        final parsed = url.contains('://') ? Uri.parse(url) : Uri.parse('http://$url');
        final port = parsed.hasPort ? parsed.port : (parsed.scheme == 'https' ? 443 : 80);
        final hostPort = '${parsed.host}:$port';
        http.findProxy = (uri) => 'PROXY $hostPort';
        break;
      }
    }
    return http;
  }

  /// Extra body fields for a player request: the PO token when one is
  /// available, nothing otherwise.
  static Future<Map<String, Object?>> integrityDimensions(String videoId, InnerTubeClient client) async {
    final provider = poTokenProvider;
    if (provider == null) return const {};
    try {
      final token = await provider(videoId, client).timeout(const Duration(seconds: 8), onTimeout: () => null);
      if (token == null || token.isEmpty) return const {};
      return {
        'serviceIntegrityDimensions': {'poToken': token},
      };
    } catch (_) {
      return const {};
    }
  }

  static void _rememberVisitor(Object? json) {
    if (json is! Map) return;
    final context = json['responseContext'];
    if (context is! Map) return;
    final visitor = context['visitorData'];
    if (visitor is String && visitor.isNotEmpty) visitorData = visitor;
  }

  static Future<InnerTubeResponse> post(
    InnerTubeClient client,
    String path,
    Map<String, Object?> body, {
    Duration timeout = defaultTimeout,
    Map<String, String> headers = const {},
  }) async {
    final http = _client(timeout);
    try {
      final host = client.useMusicPlayerEndpoint ? 'music.youtube.com' : 'www.youtube.com';
      final request = await http.postUrl(Uri.parse('https://$host/youtubei/v1/$path?prettyPrint=false'));
      request.headers.contentType = ContentType.json;
      request.headers.set('user-agent', client.userAgent);
      request.headers.set('x-youtube-client-name', client.nameId);
      request.headers.set('x-youtube-client-version', client.version);
      request.headers.set('origin', 'https://www.youtube.com');
      headers.forEach(request.headers.set);
      final visitor = visitorData;
      if (visitor != null) request.headers.set('x-goog-visitor-id', visitor);
      request.write(
        jsonEncode({
          'context': {
            if (client.isEmbedded)
              'thirdParty': {'embedUrl': 'https://www.reddit.com/'},
            'client': {
              ...client.contextClient(),
              if (visitor != null) 'visitorData': visitor,
            },
          },
          ...body,
        }),
      );
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        await response.drain<void>();
        return InnerTubeResponse(response.statusCode, null, 'http ${response.statusCode}');
      }
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      final decoded = jsonDecode(text);
      _rememberVisitor(decoded);
      return InnerTubeResponse(response.statusCode, decoded);
    } catch (error) {
      return InnerTubeResponse(0, null, '$error');
    } finally {
      http.close(force: true);
    }
  }

  static Future<InnerTubeResponse> get(
    String url, {
    Duration timeout = defaultTimeout,
    String userAgent = 'Mozilla/5.0',
    Map<String, String> headers = const {},
  }) async {
    final http = _client(timeout);
    try {
      final request = await http.getUrl(Uri.parse(url));
      request.headers.set('user-agent', userAgent);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        await response.drain<void>();
        return InnerTubeResponse(response.statusCode, null, 'http ${response.statusCode}');
      }
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      final decoded = jsonDecode(text);
      _rememberVisitor(decoded);
      return InnerTubeResponse(response.statusCode, decoded);
    } catch (error) {
      return InnerTubeResponse(0, null, '$error');
    } finally {
      http.close(force: true);
    }
  }
}
