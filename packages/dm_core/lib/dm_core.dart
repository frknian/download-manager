/// Parçalı, devam ettirilebilir indirme motoru.
///
/// UI'dan bağımsızdır; `dart:io` dışında platform bağımlılığı yoktur.
library;

export 'src/adblock.dart';
export 'src/batch.dart';
export 'src/capture_server.dart';
export 'src/downloader.dart' show DownloadTask;
export 'src/exceptions.dart';
export 'src/file_name.dart' show isDownloadableResponse, sanitizeFileName;
export 'src/file_ops.dart' show retryFileOperation;
export 'src/hash_verify.dart' show isValidSha256, normalizeSha256, sha256OfFile;
export 'src/media_detect.dart';
export 'src/media_engine.dart'
    show
        MediaEngine,
        MediaProcess,
        MediaRunResult,
        ProcessMediaEngine,
        mediaEngine;
export 'src/media.dart'
    show
        MediaEntry,
        MediaFormat,
        MediaInfo,
        MediaItem,
        MediaOptions,
        MediaQuality,
        MediaToolPaths,
        isLikelyMediaUrl,
        isMediaSupported,
        locateMediaTools,
        mediaInstallHint,
        mediaToolVersion,
        netscapeCookies,
        probeMedia;
export 'src/metadata_store.dart'
    show
        DownloadMetadata,
        MetadataStore,
        metaPathFor,
        partPathFor,
        stripSensitiveHeaders;
export 'src/models.dart';
export 'src/probe.dart'
    show
        ProbeResult,
        isSameOrigin,
        openUrlFollowingRedirects,
        probeUrl,
        validateDownloadUri,
        withoutCredentialHeaders;
export 'src/queue.dart';
export 'src/retry.dart' show RetryPolicy;
export 'src/segment.dart' show Segment, planSegments;
export 'src/speed_meter.dart' show SpeedMeter;
export 'src/torrent_worker.dart' show deleteTorrentFolder;
