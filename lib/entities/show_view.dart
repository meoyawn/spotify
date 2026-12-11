part of 'view.dart';

/// Podcast show page: cover header, About text and the episode list as cards.
extension on _EntityViewState {
  Widget _showPage(BuildContext context, EntityDetails entity, EntityState state) => LayoutBuilder(
    builder: (context, bounds) {
      _loadMoreAfterLayout();
      final width = bounds.maxWidth;
      final inset = width < 600 ? 16.0 : 32.0;
      final compact = width < 560;
      final size = compact ? 144.0 : width < 900 ? 192.0 : 232.0;
      final color = entity.data.containsKey('color') ? _entityColor(entity) : const Color(0xff535353);
      final publisher = entity.data['publisher'] as String? ?? '';
      final artwork = Container(width: size, height: size,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), boxShadow: const [
          BoxShadow(color: Color(0x80000000), blurRadius: 24, offset: Offset(0, 8)),
        ]), child: ClipRRect(borderRadius: BorderRadius.circular(8),
          child: widget.artworkBuilder?.call(context, entity) ?? const ColoredBox(color: Color(0xff282828))));
      final title = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Podcast', style: TextStyle(fontSize: 14)),
        const SizedBox(height: 8),
        _EntityTitle(text: entity.name, compact: compact),
        if (publisher.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(publisher, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: compact ? 16 : 24, fontWeight: FontWeight.w700))),
      ]);
      final header = Container(padding: EdgeInsets.fromLTRB(inset, compact ? 24 : 68, inset, 24),
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [color, Color.lerp(color, Colors.black, 0.48)!])),
        child: compact ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: artwork), const SizedBox(height: 24), title,
        ]) : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          artwork, const SizedBox(width: 24), Expanded(child: title),
        ]));
      final rows = state.rows;
      return NotificationListener<ScrollNotification>(onNotification: (event) {
        if (event.depth == 0 && event.metrics.axis == Axis.vertical) _loadMoreAfterLayout();
        return false;
      }, child: CustomScrollView(key: PageStorageKey('show:${entity.uri}'), controller: _scroll, slivers: [
        SliverToBoxAdapter(child: SpotifyLinkContextMenu(uri: entity.uri, child: header)),
        if (state.phase == EntityPhase.loading) const SliverToBoxAdapter(
          child: LinearProgressIndicator(minHeight: 2, color: Color(0xff1ed760))),
        SliverToBoxAdapter(child: Container(padding: EdgeInsets.symmetric(horizontal: inset),
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter,
            end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.black, .60)!, const Color(0xff121212)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Row(children: [
              PopupMenuButton<String>(tooltip: 'More options',
                onSelected: (value) => value == 'refresh' ? unawaited(widget.controller.refresh())
                  : unawaited(selectSpotifyLinkMenuItem(context, entity.uri, value)),
                itemBuilder: (_) => [
                  if (spotifyShareLink(entity.uri) != null) ...spotifyLinkMenuItems(context, entity.uri),
                  const PopupMenuItem(value: 'refresh', child: Text('Refresh'))],
                child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.more_horiz, size: 28))),
            ])),
            if (state.error != null && state.phase == EntityPhase.failed)
              _error('Couldn’t refresh this podcast', widget.controller.refresh),
            if (entity.description.isNotEmpty) ...[
              const Text('About', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(entity.description, maxLines: 4, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, height: 1.5, color: Color(0xffb3b3b3))),
              const SizedBox(height: 40),
            ],
            const Text('All Episodes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0x1affffff)),
            if (rows.isEmpty && state.phase == EntityPhase.ready) const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Text('There are no episodes yet.', textAlign: TextAlign.center, style: _secondary)),
          ]))),
        SliverPadding(padding: EdgeInsets.symmetric(horizontal: inset), sliver: SliverList.builder(
          itemCount: rows.length, itemBuilder: (context, index) {
            final row = rows[index];
            if (!row.isSupported) return const SizedBox.shrink();
            final current = _isCurrent(row);
            return _ShowEpisodeCard(key: ValueKey(row.uri), row: row, current: current,
              playing: current && widget.isPlaying, compact: width < 640,
              artwork: widget.rowArtworkBuilder?.call(context, row),
              onPlay: widget.onPlay == null || !row.canRequestPlayback ? null
                : current && widget.onTogglePlay != null ? widget.onTogglePlay
                : () => widget.onPlay!(EntityPlaybackSelection(entity: entity, row: row, rowIndex: index, rows: rows)));
          })),
        SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(inset, 24, inset, 40), child:
          state.error != null && state.phase != EntityPhase.failed
            ? _error('Couldn’t load more episodes', widget.controller.loadMore)
            : state.isLoadingMore ? const Center(child: CircularProgressIndicator(color: Color(0xff1ed760)))
            : const SizedBox.shrink())),
      ]));
    });
}

class _ShowEpisodeCard extends StatefulWidget {
  const _ShowEpisodeCard({super.key, required this.row, required this.current, required this.playing,
    required this.compact, this.artwork, this.onPlay});
  final EntityRow row;
  final bool current, playing, compact;
  final Widget? artwork;
  final VoidCallback? onPlay;

  @override State<_ShowEpisodeCard> createState() => _ShowEpisodeCardState();
}

class _ShowEpisodeCardState extends State<_ShowEpisodeCard> {
  bool _hovered = false;

  @override Widget build(BuildContext context) {
    final row = widget.row;
    final show = (row.data['show'] as Map?)?['name'] as String? ?? '';
    final description = (row.data['description'] as String? ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final release = row.data['releaseDate'] as Map?;
    final date = release == null ? null : DateTime.utc(release['year'] as int,
      math.max(1, release['month'] as int? ?? 1), math.max(1, release['day'] as int? ?? 1));
    final duration = row.durationMs;
    final summary = [
      if (date != null) playlistAbsoluteDate(date),
      if (duration != null && duration > 0) _totalDuration(duration),
    ].join(' • ');
    final artworkSize = widget.compact ? 72.0 : 112.0;
    return Column(children: [
      MouseRegion(onEnter: (_) => setState(() => _hovered = true), onExit: (_) => setState(() => _hovered = false),
        child: Material(color: _hovered ? const Color(0x1affffff) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(borderRadius: BorderRadius.circular(8), onTap: widget.onPlay,
            child: Padding(padding: const EdgeInsets.all(16), child: Row(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox.square(dimension: artworkSize,
                  child: widget.artwork ?? const ColoredBox(color: Color(0xff282828)))),
                SizedBox(width: widget.compact ? 16 : 24),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(row.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, height: 1.3,
                    color: widget.current ? const Color(0xff1ed760) : Colors.white)),
                  if (show.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
                    child: Text(show, maxLines: 1, overflow: TextOverflow.ellipsis, style: _secondary)),
                  if (description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8),
                    child: Text(description, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: _secondary.copyWith(height: 1.4))),
                  const SizedBox(height: 12),
                  Row(children: [
                    if (row.isExplicit) Padding(padding: const EdgeInsets.only(right: 8), child: DecoratedBox(
                      decoration: BoxDecoration(color: const Color(0xffb3b3b3), borderRadius: BorderRadius.circular(2)),
                      child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Text('E', style: TextStyle(fontSize: 10, color: Colors.black, fontWeight: FontWeight.w700))))),
                    if (row.data['mediaType'] == 'video') const Padding(padding: EdgeInsets.only(right: 8),
                      child: Tooltip(message: 'Video podcast (audio only here)',
                        child: Icon(Icons.videocam_outlined, size: 16, color: Color(0xffb3b3b3)))),
                    Expanded(child: Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: _secondary.copyWith(fontSize: 13))),
                    const SizedBox(width: 16),
                    DesktopIconButton(tooltip: widget.playing ? 'Pause ${row.name}' : 'Play ${row.name}',
                      size: 32, padding: EdgeInsets.zero, backgroundColor: Colors.white, color: Colors.black,
                      onPressed: widget.onPlay,
                      icon: Icon(widget.playing ? SpotifyShellIcons.pause : SpotifyShellIcons.play, size: 14)),
                  ]),
                ])),
              ]))))),
      const Divider(height: 1, color: Color(0x1affffff)),
    ]);
  }
}

/// Podcast episode page as the 1.3.9.2055 original lays out `/episode/<id>`:
/// cover header with "Podcast Episode", title and show link; date and length;
/// play and options; "See all episodes"; then the description. Download,
/// Your Episodes, comments and follow are not implemented.
extension on _EntityViewState {
  Widget _episodePage(BuildContext context, EntityDetails entity, EntityState state) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth;
      final inset = width < 600 ? 16.0 : 32.0;
      final compact = width < 560;
      final size = compact ? 144.0 : width < 900 ? 192.0 : 232.0;
      final color = entity.data.containsKey('color') ? _entityColor(entity) : const Color(0xff535353);
      final row = state.rows.where((row) => row.isSupported).firstOrNull;
      final show = (entity.data['show'] as Map?)?.cast<String, Object?>();
      final showLink = show == null ? null : EntityLink.fromJson(show, type: 'show');
      final current = row != null && _isCurrent(row);
      final playing = current && widget.isPlaying;
      final release = entity.data['releaseDate'] as Map?;
      final date = release == null ? null : DateTime.utc(release['year'] as int,
        math.max(1, release['month'] as int? ?? 1), math.max(1, release['day'] as int? ?? 1));
      final duration = row?.durationMs;
      final summary = [
        if (date != null) playlistAbsoluteDate(date),
        if (duration != null && duration > 0) _totalDuration(duration),
      ].join(' • ');
      final canPlay = widget.onPlay != null && row != null && row.canRequestPlayback;
      final artwork = Container(width: size, height: size,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), boxShadow: const [
          BoxShadow(color: Color(0x80000000), blurRadius: 24, offset: Offset(0, 8)),
        ]), child: ClipRRect(borderRadius: BorderRadius.circular(8),
          child: widget.artworkBuilder?.call(context, entity) ?? const ColoredBox(color: Color(0xff282828))));
      final showStyle = TextStyle(fontSize: compact ? 16 : 24, fontWeight: FontWeight.w700, color: Colors.white);
      final title = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Podcast Episode', style: TextStyle(fontSize: 14)),
        const SizedBox(height: 8),
        _EntityTitle(text: entity.name, compact: compact),
        if (show?['name'] case final String name when name.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _EntityTextLink(text: name, style: showStyle, link: showLink, onNavigate: widget.onNavigate)),
      ]);
      final header = Container(padding: EdgeInsets.fromLTRB(inset, compact ? 24 : 68, inset, 24),
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [color, Color.lerp(color, Colors.black, 0.48)!])),
        child: compact ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: artwork), const SizedBox(height: 24), title,
        ]) : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          artwork, const SizedBox(width: 24), Expanded(child: title),
        ]));
      return CustomScrollView(key: PageStorageKey('episode:${entity.uri}'), controller: _scroll, slivers: [
        SliverToBoxAdapter(child: SpotifyLinkContextMenu(uri: entity.uri, child: header)),
        if (state.phase == EntityPhase.loading) const SliverToBoxAdapter(
          child: LinearProgressIndicator(minHeight: 2, color: Color(0xff1ed760))),
        SliverToBoxAdapter(child: Container(padding: EdgeInsets.fromLTRB(inset, 24, inset, 40),
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter,
            end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.black, .60)!, const Color(0xff121212)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (state.error != null && state.phase == EntityPhase.failed)
              _error('Couldn’t load this episode', widget.controller.refresh),
            if (summary.isNotEmpty) Row(children: [
              if (row?.data['mediaType'] == 'video') const Padding(padding: EdgeInsets.only(right: 8),
                child: Tooltip(message: 'Video podcast (audio only here)',
                  child: Icon(Icons.videocam_outlined, size: 16, color: Color(0xffb3b3b3)))),
              Text(summary, style: _secondary),
            ]),
            const SizedBox(height: 24),
            Row(children: [
              DesktopIconButton(tooltip: '${playing ? 'Pause' : 'Play'} ${entity.name}', size: 56,
                padding: EdgeInsets.zero,
                backgroundColor: canPlay ? const Color(0xff1ed760) : const Color(0xff2a2a2a), color: Colors.black,
                onPressed: !canPlay ? null : current && widget.onTogglePlay != null ? widget.onTogglePlay
                  : () => widget.onPlay!(EntityPlaybackSelection(entity: entity, row: row, rowIndex: 0, rows: [row])),
                icon: Icon(playing ? SpotifyShellIcons.pause : SpotifyShellIcons.play, size: 24)),
              const SizedBox(width: 16),
              PopupMenuButton<String>(tooltip: 'More options',
                onSelected: (value) => value == 'refresh' ? unawaited(widget.controller.refresh())
                  : unawaited(selectSpotifyLinkMenuItem(context, entity.uri, value)),
                itemBuilder: (_) => [
                  if (spotifyShareLink(entity.uri) != null) ...spotifyLinkMenuItems(context, entity.uri),
                  const PopupMenuItem(value: 'refresh', child: Text('Refresh'))],
                child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.more_horiz, size: 28))),
            ]),
            if (showLink != null && widget.onNavigate != null) ...[
              const SizedBox(height: 32),
              OutlinedButton(onPressed: () => widget.onNavigate!(showLink),
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, shape: const StadiumBorder(),
                  side: const BorderSide(color: Color(0xff7c7c7c)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                child: const Text('See all episodes')),
            ],
            if (entity.description.isNotEmpty) ...[
              const SizedBox(height: 40),
              const Text('Episode Description', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760),
                child: SelectableText(entity.description,
                  style: const TextStyle(fontSize: 16, height: 1.5, color: Color(0xffb3b3b3)))),
            ],
          ]))),
      ]);
    });
}
