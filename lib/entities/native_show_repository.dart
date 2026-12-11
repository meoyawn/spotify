import 'package:cancellation_token/cancellation_token.dart';

import '../protocol/generated/metadata.pb.dart' as metadata;
import '../playback/native_spotify_gid.dart';
import '../protocol/native_image_request.dart';
import 'models.dart';
import 'repository.dart';

typedef NativeShowRead = Future<metadata.Show> Function(String uri, {CancellationToken? cancellationToken});
typedef NativeEpisodeListRead = Future<List<String>> Function(String uri, {CancellationToken? cancellationToken});
typedef NativeEpisodesRead = Future<Map<String, metadata.Episode>> Function(List<String> uris,
  {CancellationToken? cancellationToken});

/// Show page as the 1.3.9.2055 original loads it (show-netlog capture): ShowV4
/// (`show_cosmos`) for the header, the playlist service's show list
/// (`GET playlist/v2/show/<id>`) for ordered episode identities, and EpisodeV4
/// (`track_metadata_loader`) only for the rows actually requested.
class NativeShowEntityRepository implements EntityRepository {
  NativeShowEntityRepository({required this.readShow, required this.readEpisodeList, required this.readEpisodes,
    required this.imageUrlTemplate, this.pageSize = 20});

  final NativeShowRead readShow;
  final NativeEpisodeListRead readEpisodeList;
  final NativeEpisodesRead readEpisodes;
  final String imageUrlTemplate;
  final int pageSize;

  @override
  Future<EntityPage> open(String uri, {CancellationToken? cancellationToken}) async {
    cancellationToken?.throwIfCancelled();
    if (uri.startsWith('spotify:episode:')) return _openEpisode(uri, cancellationToken: cancellationToken);
    final (show, episodes) = await (readShow(uri, cancellationToken: cancellationToken),
      readEpisodeList(uri, cancellationToken: cancellationToken)).wait;
    cancellationToken?.throwIfCancelled();
    final details = EntityDetails.fromJson({
      'type': 'show', 'uri': uri, 'name': show.name,
      'publisher': show.publisher,
      'description': show.description,
      'images': _images(show.coverImage),
      'mediaType': switch (show.mediaType) {
        metadata.Show_MediaType.VIDEO => 'video',
        metadata.Show_MediaType.AUDIO => 'audio',
        _ => 'mixed',
      },
      'isExplicit': show.explicit,
      'nrTracks': episodes.length,
      'episodeUris': episodes,
      'canRequestPlayback': episodes.isNotEmpty,
    });
    return EntityPage(details: details,
      tracks: await tracks(details, offset: 0, cancellationToken: cancellationToken));
  }

  @override
  Future<EntityTrackPage> tracks(EntityDetails details, {required int offset, int? limit,
      CancellationToken? cancellationToken}) async {
    cancellationToken?.throwIfCancelled();
    if (details.type == 'episode') {
      return EntityTrackPage(rows: [EntityRow.fromJson(details.data)], offset: 0, limit: 1, totalLength: 1);
    }
    final uris = (details.data['episodeUris'] as List? ?? const []).cast<String>();
    final count = limit ?? pageSize;
    final selected = uris.skip(offset).take(count).toList(growable: false);
    if (selected.isEmpty) return EntityTrackPage(offset: offset, limit: count, totalLength: uris.length);
    final episodes = await readEpisodes(selected, cancellationToken: cancellationToken);
    cancellationToken?.throwIfCancelled();
    final show = {'type': 'show', 'uri': details.uri, 'name': details.name,
      'publisher': details.data['publisher'], 'images': details.images};
    return EntityTrackPage(rows: [
      for (final uri in selected)
        if (episodes[uri] case final metadata.Episode episode) _episodeRow(uri, episode, show)
        else EntityRow.unsupported(source: {'uri': uri}),
    ], offset: offset, limit: count, totalLength: uris.length,
      nextOffset: offset + selected.length < uris.length ? offset + selected.length : null);
  }

  /// Episode page (1.3.9.2055 `/episode/<id>`, episode-page capture): the
  /// original reuses its loaded EpisodeV4; its show_cosmos show read, follow
  /// state, comments and leavebehind ad requests are not needed here because
  /// EpisodeV4 already names the show.
  Future<EntityPage> _openEpisode(String uri, {CancellationToken? cancellationToken}) async {
    final episode = (await readEpisodes([uri], cancellationToken: cancellationToken))[uri];
    cancellationToken?.throwIfCancelled();
    if (episode == null) throw const EntityQueryError({'message': 'This episode is unavailable.'});
    final show = episode.show;
    final showImages = _images(show.coverImage);
    final data = _episodeFields(uri, episode, {
      'type': 'show', 'name': show.name, 'publisher': show.publisher, 'images': showImages,
      if (show.gid.length == 16) 'uri': nativeSpotifyEntityUri('show', show.gid),
    });
    final details = EntityDetails.fromJson(data);
    return EntityPage(details: details, tracks: EntityTrackPage(rows: [EntityRow.fromJson(data)],
      offset: 0, limit: 1, totalLength: 1));
  }

  EntityRow _episodeRow(String uri, metadata.Episode episode, EntityJson show) =>
    EntityRow.fromJson(_episodeFields(uri, episode, show));

  EntityJson _episodeFields(String uri, metadata.Episode episode, EntityJson show) {
    final images = _images(episode.coverImage);
    final date = episode.hasPublishTime() ? episode.publishTime : null;
    return {
      'type': 'episode', 'uri': uri, 'name': episode.name,
      'description': episode.description,
      'images': images.isEmpty ? show['images'] : images,
      'duration': {'milliseconds': episode.duration},
      if (date != null && date.year > 0) 'releaseDate': {
        'year': date.year, 'month': date.month, 'day': date.day},
      'mediaType': episode.video.isNotEmpty ? 'video' : 'audio',
      'isExplicit': episode.explicit,
      // Admission remains the server's: metadata status, license and storage.
      'canRequestPlayback': true,
      // Player metadata projects an episode's show from album_uri/album_title.
      'album': {'type': 'show', 'uri': show['uri'], 'name': show['name']},
      'show': show,
    };
  }

  List<EntityJson> _images(metadata.ImageGroup group) => [
    for (final image in group.image)
      if (image.fileId.length == 20) {
        'url': nativeImageUrlForId(image.fileId, template: imageUrlTemplate),
        if (image.hasWidth()) 'width': image.width,
        if (image.hasHeight()) 'height': image.height,
      },
  ];
}
