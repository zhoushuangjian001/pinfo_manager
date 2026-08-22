import 'dart:io';

import 'package:path/path.dart' as p;

import '../../data/package/data_package_store.dart';

class PackageDiscoveryService {
  PackageDiscoveryService(
    this._store, {
    Future<List<PackageVolume>> Function()? volumeLoader,
  }) : _volumeLoader = volumeLoader ?? _loadMountedVolumes;

  static const _maximumDirectoryDepth = 2;
  static const _maximumDirectoriesPerVolume = 2000;

  final DataPackageStore _store;
  final Future<List<PackageVolume>> Function() _volumeLoader;

  Future<PackageDiscoveryResult> scan() async {
    final volumes = await _volumeLoader();
    final packages = <DiscoveredDataPackage>[];
    final visitedPaths = <String>{};

    for (final volume in volumes) {
      final packageDirectories = await _findPackageDirectories(volume.root);
      for (final packageDirectory in packageDirectories) {
        final normalizedPath = p.normalize(packageDirectory.absolute.path);
        if (!visitedPaths.add(normalizedPath)) continue;

        try {
          final metadata = await _store.inspectPackage(packageDirectory);
          packages.add(
            DiscoveredDataPackage(volume: volume, metadata: metadata),
          );
        } on FileSystemException {
          // A removable drive can disappear while it is being scanned.
        } on DataPackageException {
          // Invalid package-like folders are not offered as available packages.
        } on FormatException {
          // A malformed package.json is not safe to open from discovery.
        } on Object {
          // Unexpected manifest shapes are treated as invalid scan candidates.
        }
      }
    }

    packages.sort((left, right) {
      final townComparison = left.metadata.manifest.townName.compareTo(
        right.metadata.manifest.townName,
      );
      if (townComparison != 0) return townComparison;
      return left.metadata.manifest.packageName.compareTo(
        right.metadata.manifest.packageName,
      );
    });

    return PackageDiscoveryResult(
      scannedVolumes: volumes,
      packages: packages,
      scannedAt: DateTime.now(),
    );
  }

  Future<List<Directory>> _findPackageDirectories(Directory root) async {
    if (!await root.exists()) return const [];

    final found = <Directory>[];
    final queue = <_DirectoryScanTarget>[
      _DirectoryScanTarget(directory: root, depth: 0),
    ];
    var visitedDirectoryCount = 0;

    while (queue.isNotEmpty &&
        visitedDirectoryCount < _maximumDirectoriesPerVolume) {
      final target = queue.removeAt(0);
      visitedDirectoryCount += 1;

      if (_isPackageDirectory(target.directory)) {
        found.add(target.directory);
        continue;
      }
      if (target.depth >= _maximumDirectoryDepth) continue;

      try {
        await for (final entity in target.directory.list(followLinks: false)) {
          if (entity is! Directory) continue;
          final name = p.basename(entity.path);
          if (name.startsWith('.') && !name.endsWith('.populationpkg')) {
            continue;
          }
          queue.add(
            _DirectoryScanTarget(directory: entity, depth: target.depth + 1),
          );
        }
      } on FileSystemException {
        // Skip unreadable folders and continue scanning the rest of the drive.
      }
    }

    return found;
  }

  bool _isPackageDirectory(Directory directory) {
    if (!directory.path.endsWith('.populationpkg')) return false;
    return File(
      p.join(directory.path, DataPackageStore.packageJsonName),
    ).existsSync();
  }

  static Future<List<PackageVolume>> _loadMountedVolumes() async {
    if (Platform.isMacOS) {
      return _volumesBelow(Directory('/Volumes'));
    }
    if (Platform.isWindows) {
      final volumes = <PackageVolume>[];
      for (var code = 'D'.codeUnitAt(0); code <= 'Z'.codeUnitAt(0); code++) {
        final letter = String.fromCharCode(code);
        final root = Directory('$letter:\\');
        if (root.existsSync()) {
          volumes.add(PackageVolume(label: '$letter 盘', root: root));
        }
      }
      return volumes;
    }
    if (Platform.isLinux) {
      final username = Platform.environment['USER'];
      final roots = <Directory>[
        if (username != null && username.isNotEmpty)
          Directory('/run/media/$username'),
        if (username != null && username.isNotEmpty)
          Directory('/media/$username'),
        Directory('/mnt'),
      ];
      final volumes = <PackageVolume>[];
      for (final root in roots) {
        volumes.addAll(await _volumesBelow(root));
      }
      return volumes;
    }
    return const [];
  }

  static Future<List<PackageVolume>> _volumesBelow(Directory directory) async {
    if (!await directory.exists()) return const [];
    final volumes = <PackageVolume>[];
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! Directory) continue;
        volumes.add(
          PackageVolume(label: p.basename(entity.path), root: entity),
        );
      }
    } on FileSystemException {
      return const [];
    }
    return volumes;
  }
}

class PackageDiscoveryResult {
  const PackageDiscoveryResult({
    required this.scannedVolumes,
    required this.packages,
    required this.scannedAt,
  });

  final List<PackageVolume> scannedVolumes;
  final List<DiscoveredDataPackage> packages;
  final DateTime scannedAt;
}

class PackageVolume {
  const PackageVolume({required this.label, required this.root});

  final String label;
  final Directory root;
}

class DiscoveredDataPackage {
  const DiscoveredDataPackage({required this.volume, required this.metadata});

  final PackageVolume volume;
  final DataPackageMetadata metadata;
}

class _DirectoryScanTarget {
  const _DirectoryScanTarget({required this.directory, required this.depth});

  final Directory directory;
  final int depth;
}
