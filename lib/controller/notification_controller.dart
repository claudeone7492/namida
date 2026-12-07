import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:namida/controller/json_to_history_parser.dart';
import 'package:namida/controller/platform/base.dart';
import 'package:namida/controller/platform/permission_manager/permission_manager.dart';
import 'package:namida/controller/settings_controller.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/constants.dart';
import 'package:namida/core/enums.dart';
import 'package:namida/core/extensions.dart';
import 'package:namida/youtube/class/download_task_base.dart';

class NotificationManager {
  static final instance = NotificationManager._platform();
  const NotificationManager._();

  static NotificationManager _platform() {
    return NamidaPlatformBuilder.initValue(
      android: const NotificationManager._(),
      ios: const _NotificationManagerSuppressed._(),
      windows: const _NotificationManagerSuppressed._(),
      linux: const _NotificationManagerSuppressed._(),
      macos: const _NotificationManagerSuppressed._(),
    );
  }

  static final _flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

  /// Set by the daily notification service so this controller stays free of
  /// feature imports while still receiving notification taps.
  static void Function(String payload)? onBossNotificationTap;

  static bool _didInitTimezones = false;

  static final _initCompleter = Completer<void>();

  /// Completes after [init] has configured the plugin.
  static Future<void> get waitForInit => _initCompleter.future;

  static const _historyImportID = 1;
  static const _historyImportPayload = 'history_import';
  static const _historyImportChannelName = 'History Import';
  static const _historyImportChannelDescription = 'Imports Tracks to History from a source';

  static const _youtubeDownloadID = 2;
  static const _youtubeDownloadPayload = 'youtube_download';
  static const _youtubeDownloadChannelName = 'Downloads';
  static const _youtubeDownloadChannelDescription = 'Downlaod content from youtube';

  static const _serverCachePayload = 'server_cache';
  static const _serverCacheTag = 'server_cache';

  /// requested once a notification is about to be shown, see [ensurePermissionGranted].
  static const _darwinInitializationSettings = DarwinInitializationSettings(
    requestAlertPermission: false,
    requestBadgePermission: false,
    requestSoundPermission: false,
  );

  static Future<bool?> init() async {
    if (!_didInitTimezones) {
      _didInitTimezones = true;
      tzdata.initializeTimeZones();
    }
    try {
      final didInit = await _flutterLocalNotificationsPlugin.initialize(
        settings: InitializationSettings(
          android: const AndroidInitializationSettings('ic_stat_musicnote'),
          windows: WindowsInitializationSettings(
            appName: Branding.appName,
            appUserModelId: 'namidaco.namida.notification',
            guid: '51435cfe-f7be-4a73-82c1-50d53a8e7ae6',
            iconPath: AppPaths.NAMIDA_LOGO_LAYER,
          ),
          linux: const LinuxInitializationSettings(
            defaultActionName: 'namidaco.namida.notification',
          ),
          iOS: _darwinInitializationSettings,
          macOS: _darwinInitializationSettings,
        ),
        onDidReceiveBackgroundNotificationResponse: _onDidReceiveLocalNotification,
        onDidReceiveNotificationResponse: _onDidReceiveLocalNotification,
      );
      await _flutterLocalNotificationsPlugin.cancelAll();
      return didInit;
    } finally {
      if (!_initCompleter.isCompleted) _initCompleter.complete();
    }
  }

  Future<void> ensurePermissionGranted() async {
    try {
      await PermissionManager.platform.requestNotificationsPermission();
    } catch (_) {}
  }

  static void mediaNotification({
    required String title,
    required String subText,
    required String subtitle,
    String? imagePath,
    required int progressMS,
    required int durationMS,
    required DateTime displayTime,
    required Color? color,
  }) {
    const id = 10;
    final pic = imagePath == null ? null : FilePathAndroidBitmap(imagePath);

    _flutterLocalNotificationsPlugin.show(
      id: id,
      title: title,
      body: subtitle,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          '$id',
          'media',
          channelDescription: 'media',
          groupKey: '$id',
          category: AndroidNotificationCategory.progress,
          setAsGroupSummary: true,
          channelShowBadge: false,
          importance: Importance.high,
          priority: Priority.high,
          onlyAlertOnce: true,
          showProgress: true,
          ongoing: true,
          visibility: NotificationVisibility.public,
          styleInformation: const MediaStyleInformation(), // this gets displayed instead of subtitle
          largeIcon: pic,
          progress: progressMS,
          maxProgress: durationMS,
          icon: 'ic_stat_musicnote',
          subText: subText,
          color: color,
          colorized: true,
          // showWhen: displayTime != null,
          when: displayTime.millisecondsSinceEpoch,
          // tag: tag,
        ),
      ),
      // payload: payload,
    );
  }

  /// false when [downloadYoutubeNotification] shows nothing, its title & image don't need to be fetched.
  bool get postsDownloadProgress => true;

  void downloadYoutubeNotification({
    required DownloadTaskFilename filenameWrapper,
    required String title,
    required String Function(String progressText) subtitle,
    String? imagePath,
    required int progress,
    required int total,
    required DateTime displayTime,
    required bool isRunning,
  }) {
    _createProgressNotification(
      id: _youtubeDownloadID,
      progress: progress,
      maxProgress: total,
      title: title,
      subtitle: subtitle,
      channelName: _youtubeDownloadChannelName,
      channelDescription: _youtubeDownloadChannelDescription,
      payload: _youtubeDownloadPayload,
      imagePath: imagePath,
      isInBytes: true,
      tag: filenameWrapper.key,
      displayTime: displayTime,
      ongoing: isRunning,
    );
  }

  Future<void> removeDownloadingYoutubeNotification({required DownloadTaskFilename filenameWrapper}) async {
    await _flutterLocalNotificationsPlugin.cancel(id: _youtubeDownloadID, tag: filenameWrapper.key);
  }

  void doneDownloadingYoutubeNotification({
    required DownloadTaskFilename filenameWrapper,
    required String videoTitle,
    required String subtitle,
    required bool failed,
    String? imagePath,
  }) async {
    final key = filenameWrapper.key;
    await _flutterLocalNotificationsPlugin.cancel(id: _youtubeDownloadID, tag: key);
    _createNotification(
      id: _youtubeDownloadID,
      title: videoTitle,
      body: subtitle,
      subText: failed ? 'error' : '100% ✓',
      channelName: _youtubeDownloadChannelName,
      channelDescription: _youtubeDownloadChannelDescription,
      payload: _youtubeDownloadPayload,
      imagePath: imagePath,
      isInBytes: true,
      tag: key,
      displayTime: DateTime.now(),
    );
  }

  void serverCacheNotification({
    required String title,
    required String Function(String progressText) subtitle,
    required int progress,
    required int total,
    required DateTime displayTime,
    required bool isRunning,
  }) {
    _createProgressNotification(
      id: _youtubeDownloadID,
      progress: progress,
      maxProgress: total,
      title: title,
      subtitle: subtitle,
      channelName: _youtubeDownloadChannelName,
      channelDescription: _youtubeDownloadChannelDescription,
      payload: _serverCachePayload,
      isInBytes: true,
      tag: _serverCacheTag,
      displayTime: displayTime,
      ongoing: isRunning,
    );
  }

  Future<void> removeServerCacheNotification() async {
    await _flutterLocalNotificationsPlugin.cancel(id: _youtubeDownloadID, tag: _serverCacheTag);
  }

  void doneServerCacheNotification({
    required String title,
    required String subtitle,
    required bool failed,
  }) async {
    await removeServerCacheNotification();
    _createNotification(
      id: _youtubeDownloadID,
      title: title,
      body: subtitle,
      subText: failed ? 'error' : '100% ✓',
      channelName: _youtubeDownloadChannelName,
      channelDescription: _youtubeDownloadChannelDescription,
      payload: _serverCachePayload,
      isInBytes: false,
      tag: _serverCacheTag,
      displayTime: DateTime.now(),
    );
  }

  void importHistoryNotification(String title, int parsed, int total, DateTime displayTime) {
    _createProgressNotification(
      id: _historyImportID,
      progress: parsed,
      maxProgress: total,
      title: title,
      subtitle: (progressText) => progressText,
      channelName: _historyImportChannelName,
      channelDescription: _historyImportChannelDescription,
      payload: _historyImportPayload,
      isInBytes: false,
      displayTime: displayTime,
    );
  }

  void doneImportingHistoryNotification(String title, String resultsText) {
    _createNotification(
      id: _historyImportID,
      title: title,
      body: resultsText,
      channelName: _historyImportChannelName,
      channelDescription: _historyImportChannelDescription,
      subText: '100% ✓',
      payload: _historyImportPayload,
      isInBytes: false,
      displayTime: DateTime.now(),
    );
  }

  void failedImportingHistoryNotification(String title, String error) {
    _createNotification(
      id: _historyImportID,
      title: title,
      body: error,
      channelName: _historyImportChannelName,
      channelDescription: _historyImportChannelDescription,
      subText: 'error',
      payload: '',
      isInBytes: false,
      displayTime: DateTime.now(),
    );
  }

  static void _onDidReceiveLocalNotification(NotificationResponse details) async {
    final payload = details.payload;
    if (payload != null && payload.startsWith(Branding.dailyNotificationPayloadPrefix)) {
      onBossNotificationTap?.call(payload);
      return;
    }
    if (payload == _historyImportPayload) {
      JsonToHistoryParser.inst.showParsingProgressDialog();
    }
  }

  /// Payload that launched the app, if it was opened by a daily notification.
  static Future<String?> takeInitialBossPayload() async {
    try {
      final details = await _flutterLocalNotificationsPlugin.getNotificationAppLaunchDetails();
      final payload = details?.notificationResponse?.payload;
      if (payload != null && payload.startsWith(Branding.dailyNotificationPayloadPrefix)) return payload;
    } catch (_) {}
    return null;
  }

  static Future<void> scheduleBossDailyNotification({
    required int id,
    required String title,
    required String body,
    required DateTime date,
    required String payload,
    String? imagePath,
    String? imageUrl,
  }) async {
    final location = tz.getLocation(Branding.dailyNotificationTimezone);
    final scheduledDate = tz.TZDateTime(
      location,
      date.year,
      date.month,
      date.day,
      date.hour,
      date.minute,
    );
    final artFile = await _notificationArtFile(imagePath, imageUrl);
    final picture = artFile == null
        ? null
        : BigPictureStyleInformation(
            FilePathAndroidBitmap(artFile),
            largeIcon: FilePathAndroidBitmap(artFile),
            contentTitle: title,
            summaryText: body,
          );
    await _flutterLocalNotificationsPlugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          Branding.dailyNotificationChannelId,
          Branding.dailyNotificationChannelName,
          channelDescription: Branding.dailyNotificationChannelDescription,
          channelShowBadge: true,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_musicnote',
          styleInformation: picture ?? BigTextStyleInformation(body),
          largeIcon: picture?.bigPicture,
        ),
        iOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
        macOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  /// Immediate release notification, separate from the six daily slots.
  static Future<void> showBossReleaseNotification({
    required int id,
    required String title,
    required String body,
    required String payload,
    String? imagePath,
    String? imageUrl,
  }) async {
    final artFile = await _notificationArtFile(imagePath, imageUrl);
    final picture = artFile == null
        ? null
        : BigPictureStyleInformation(
            FilePathAndroidBitmap(artFile),
            largeIcon: FilePathAndroidBitmap(artFile),
            contentTitle: title,
            summaryText: body,
          );
    await _flutterLocalNotificationsPlugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          Branding.bossReleaseChannelId,
          Branding.bossReleaseChannelName,
          channelDescription: Branding.bossReleaseChannelDescription,
          channelShowBadge: true,
          importance: Importance.max,
          priority: Priority.max,
          icon: 'ic_stat_musicnote',
          styleInformation: picture ?? BigTextStyleInformation(body),
          largeIcon: picture?.bigPicture,
        ),
        iOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
        macOS: const DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
      ),
      payload: payload,
    );
  }

  /// Downloads a remote cover once and reuses it for every scheduled slot.
  static Future<String?> _notificationArtFile(String? imagePath, String? imageUrl) async {
    if (imagePath != null && File(imagePath).existsSync()) return imagePath;
    if (imageUrl == null || imageUrl.isEmpty) return null;
    try {
      final dir = Directory('${Directory.systemTemp.path}/boss_notification_art');
      await dir.create(recursive: true);
      final file = File('${dir.path}/${imageUrl.hashCode}.img');
      if (await file.exists() && await file.length() > 0) return file.path;
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      try {
        final request = await client.getUrl(Uri.parse(imageUrl));
        request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0');
        final response = await request.close().timeout(const Duration(seconds: 15));
        if (response.statusCode != HttpStatus.ok) return null;
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response) {
          builder.add(chunk);
        }
        final bytes = builder.takeBytes();
        if (bytes.isEmpty) return null;
        await file.writeAsBytes(bytes, flush: true);
        return file.path;
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return null;
    }
  }

  static Future<void> cancelBossDailyNotifications() async {
    const end = Branding.dailyNotificationFirstId + Branding.dailyNotificationDaysAhead * 10;
    for (var id = Branding.dailyNotificationFirstId; id < end; id++) {
      await _flutterLocalNotificationsPlugin.cancel(id: id);
    }
  }

  void _createNotification({
    required int id,
    required String title,
    required String body,
    required String subText,
    required String channelName,
    required String channelDescription,
    required String payload,
    String? imagePath,
    required bool isInBytes,
    String? tag,
    required DateTime? displayTime,
  }) {
    final pic = imagePath == null ? null : BigPictureStyleInformation(FilePathAndroidBitmap(imagePath));
    _flutterLocalNotificationsPlugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          '$id',
          channelName,
          channelDescription: channelDescription,
          channelShowBadge: true,
          importance: Importance.high,
          priority: Priority.high,
          onlyAlertOnce: true,
          ongoing: false,
          visibility: NotificationVisibility.public,
          styleInformation: pic,
          largeIcon: pic?.bigPicture,
          icon: 'ic_stat_musicnote',
          subText: subText,
          tag: tag,
          showWhen: displayTime != null,
          when: displayTime?.millisecondsSinceEpoch,
        ),
      ),
      payload: payload,
    );
  }

  static void _createProgressNotification({
    required int id,
    required int progress,
    required int maxProgress,
    required String title,
    required String Function(String progressText) subtitle,
    required String channelName,
    required String channelDescription,
    required String payload,
    required bool isInBytes,
    String? imagePath,
    String? tag,
    required DateTime? displayTime,
    bool ongoing = true,
  }) {
    final p = progress / maxProgress;
    final sub = isInBytes ? '${progress.fileSizeFormatted} / ${maxProgress.fileSizeFormatted}' : '${progress.formatDecimal()} / ${maxProgress.formatDecimal()}';

    final pic = imagePath == null ? null : FilePathAndroidBitmap(imagePath);

    _flutterLocalNotificationsPlugin.show(
      id: id,
      title: title,
      body: subtitle(sub),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          '$id',
          channelName,
          channelDescription: channelDescription,
          groupKey: '$id',
          category: AndroidNotificationCategory.progress,
          setAsGroupSummary: true,
          channelShowBadge: false,
          importance: Importance.high,
          priority: Priority.high,
          onlyAlertOnce: true,
          showProgress: true,
          ongoing: ongoing,
          visibility: NotificationVisibility.public,
          styleInformation: BigTextStyleInformation(subtitle(sub)), // this gets displayed instead of subtitle
          largeIcon: pic,
          maxProgress: maxProgress,
          icon: 'ic_stat_musicnote',
          progress: progress,
          subText: '${((p.isFinite ? p : 0) * 100).round()}%',
          showWhen: displayTime != null,
          when: displayTime?.millisecondsSinceEpoch,
          tag: tag,
        ),
      ),
      payload: payload,
    );
  }
}

class _NotificationManagerSuppressed extends NotificationManager {
  const _NotificationManagerSuppressed._() : super._();

  DownloadNotifications get _downloadNotifications => settings.youtube.downloadNotifications.value;

  @override
  bool get postsDownloadProgress => false;

  @override
  void downloadYoutubeNotification({
    required DownloadTaskFilename filenameWrapper,
    required String title,
    required String Function(String progressText) subtitle,
    String? imagePath,
    required int progress,
    required int total,
    required DateTime displayTime,
    required bool isRunning,
  }) {
    return;
  }

  @override
  void doneDownloadingYoutubeNotification({
    required DownloadTaskFilename filenameWrapper,
    required String videoTitle,
    required String subtitle,
    required bool failed,
    String? imagePath,
  }) async {
    if (_downloadNotifications == DownloadNotifications.disableAll) return;
    if (_downloadNotifications == DownloadNotifications.showFailedOnly && !failed) return;
    super.doneDownloadingYoutubeNotification(
      filenameWrapper: filenameWrapper,
      videoTitle: videoTitle,
      subtitle: subtitle,
      failed: failed,
      imagePath: imagePath,
    );
  }

  @override
  void serverCacheNotification({
    required String title,
    required String Function(String progressText) subtitle,
    required int progress,
    required int total,
    required DateTime displayTime,
    required bool isRunning,
  }) {
    return;
  }

  @override
  void doneServerCacheNotification({
    required String title,
    required String subtitle,
    required bool failed,
  }) async {
    if (_downloadNotifications == DownloadNotifications.disableAll) return;
    if (_downloadNotifications == DownloadNotifications.showFailedOnly && !failed) return;
    super.doneServerCacheNotification(
      title: title,
      subtitle: subtitle,
      failed: failed,
    );
  }

  @override
  void importHistoryNotification(String title, int parsed, int total, DateTime displayTime) {
    return;
  }
}
