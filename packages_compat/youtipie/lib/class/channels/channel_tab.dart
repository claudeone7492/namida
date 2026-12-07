class ChannelTab {
  const ChannelTab({required this.title, this.initiallySelected = false});

  static const videos = ChannelTab(title: 'Videos');
  static const shorts = ChannelTab(title: 'Shorts');
  static const playlists = ChannelTab(title: 'Playlists');
  static const live = ChannelTab(title: 'Live');
  static const home = ChannelTab(title: 'Home');

  final String title;
  final bool initiallySelected;

  bool isVideosTab() => title == videos.title;
}
