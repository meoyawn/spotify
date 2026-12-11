import 'dart:math';

import '../protocol/generated/extended_metadata.pb.dart' as metadata;
import '../protocol/generated/extension_kind.pbenum.dart';
import '../protocol/generated/metadata.pb.dart';
import '../protocol/native_http_defaults.dart';
import '../protocol/request_builder.dart';
import 'native_audio_selection.dart';
import 'spotify_requests.dart';

/// Ordinary EpisodeV4 metadata read by the original native player loader.
///
/// Original 1.3.9.2055 capture (.local/video-podcast/original-episode-netlog.json,
/// source2387): one uncompressed v0 POST with `client-feature-id:
/// track_metadata_loader` carried header country, catalogue and a fresh16-octet task_id plus
/// EPISODE_V4 per episode (an etag only on an entity it already held), and
/// returned only EPISODE_V4. Conditional etags are not reproduced here.
/// The later Free playback of that video episode reused this metadata: no
/// AUDIO_FILES (5) query and no video manifest request preceded its music
/// PlayPlay key, storage-resolve and CDN reads. Episode.audio is therefore the
/// file list. This plan performs no I/O and grants no playback permission.
final class NativeEpisodeMetadataPlan {
  NativeEpisodeMetadataPlan._(this.metadataRequest);

  factory NativeEpisodeMetadataPlan.forEpisodes({
    required Iterable<String> uris,
    required String country,
    required String catalogue,
    Random? random,
  }) {
    final selected = uris.toList(growable: false);
    // The captured show-page list batch carried two uncompressed entities.
    // Larger batches follow this application's 50-entity metadata bound; the
    // gzip threshold of other native loaders is not assumed for this operation.
    if (selected.isEmpty || selected.length > 50) {
      throw RangeError('One episode loader batch requires between 1 and 50 Episode identities');
    }
    final unique = <String>{};
    for (final uri in selected) {
      if (!RegExp(r'^spotify:episode:[0-9A-Za-z]{22}$').hasMatch(uri) || !unique.add(uri)) {
        throw ArgumentError.value(uri, 'uris', 'Unique canonical Episode URIs are required');
      }
    }
    final source = random ?? Random.secure();
    final request = metadata.BatchedEntityRequest(
      header: metadata.BatchedEntityRequestHeader(country: country, catalogue: catalogue,
        // Every captured loader batch carries a distinct16-octet task identity.
        taskId: List<int>.generate(16, (_) => source.nextInt(256))),
      entityRequest: [for (final uri in selected)
        metadata.EntityRequest(entityUri: uri, query: [
          metadata.ExtensionQuery(extensionKind: ExtensionKind.EPISODE_V4),
        ])],
    )..freeze();
    return NativeEpisodeMetadataPlan._(request);
  }

  static const operation = 'track_metadata_loader';
  final metadata.BatchedEntityRequest metadataRequest;

  RequestEnvelope envelope(SpotifyRequests requests) {
    final base = requests.extendedMetadata(metadataRequest);
    return RequestEnvelope(method: base.method, url: base.url,
      headers: nativeHeaderOverrides(base.headers, const {'client-feature-id': operation}),
      body: base.body, authorize: base.authorize, includeCredentials: base.includeCredentials,
      responseType: base.responseType, nativeTimeoutMilliseconds: base.nativeTimeoutMilliseconds,
      cancellationToken: base.cancellationToken);
  }
}

/// Episode.audio entries with their actual wire format number.
///
/// Dart protobuf moves enum numbers absent from the generated schema (the
/// captured episode carries10 and12 besides8 and0) into unknown field2 and
/// reports the default OGG_VORBIS_96. Reading the getter alone would turn
/// those unsupported files into fake Vorbis candidates; the original selected
/// the entry whose wire format is actually0.
List<NativeAudioFileCandidate> nativeEpisodeAudioCandidates(Episode episode) => [
  for (final file in episode.audio)
    if (file.fileId.length == 20)
      if (_wireFormat(file) case final int format)
        NativeAudioFileCandidate(fileId: file.fileId, format: format),
];

int? _wireFormat(AudioFile file) {
  if (file.hasFormat()) return file.format.value;
  final raw = file.unknownFields.getField(2)?.varints;
  if (raw == null || raw.isEmpty) return null;
  return raw.last.toInt();
}


/// ShowV4 read for a show page: name, publisher, description, cover and the
/// ordered episode list.
///
/// In the 1.3.9.2055 capture the show page's own extended-metadata reads carry
/// `client-feature-id: show_cosmos` (show-level traits for the audio show), and
/// its episode rows are then read through [NativeEpisodeMetadataPlan]
/// (`track_metadata_loader`, EpisodeV4 in list order). That capture served
/// ShowV4 itself from the original's cache, so this exact single-query body is
/// not an observed request; it reuses the captured header fields.
final class NativeShowMetadataPlan {
  NativeShowMetadataPlan._(this.metadataRequest);

  factory NativeShowMetadataPlan.forShow({
    required String uri,
    required String country,
    required String catalogue,
    Random? random,
  }) {
    if (!RegExp(r'^spotify:show:[0-9A-Za-z]{22}$').hasMatch(uri)) {
      throw ArgumentError.value(uri, 'uri', 'A canonical Show URI is required');
    }
    final source = random ?? Random.secure();
    final request = metadata.BatchedEntityRequest(
      header: metadata.BatchedEntityRequestHeader(country: country, catalogue: catalogue,
        taskId: List<int>.generate(16, (_) => source.nextInt(256))),
      entityRequest: [metadata.EntityRequest(entityUri: uri, query: [
        metadata.ExtensionQuery(extensionKind: ExtensionKind.SHOW_V4),
      ])],
    )..freeze();
    return NativeShowMetadataPlan._(request);
  }

  static const operation = 'show_cosmos';
  final metadata.BatchedEntityRequest metadataRequest;

  RequestEnvelope envelope(SpotifyRequests requests) {
    final base = requests.extendedMetadata(metadataRequest);
    return RequestEnvelope(method: base.method, url: base.url,
      headers: nativeHeaderOverrides(base.headers, const {'client-feature-id': operation}),
      body: base.body, authorize: base.authorize, includeCredentials: base.includeCredentials,
      responseType: base.responseType, nativeTimeoutMilliseconds: base.nativeTimeoutMilliseconds,
      cancellationToken: base.cancellationToken);
  }
}
