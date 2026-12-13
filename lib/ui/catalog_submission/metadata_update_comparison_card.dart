import 'package:esketit_music_console/ui/shared/media_image.dart';
import 'package:esketit_music_console/domain/catalog_submission.dart';
import 'package:esketit_music_console/ui/catalog_submission/album_cover_preview.dart';
import 'package:esketit_music_console/use_case/track/storage/tracks_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class MetadataUpdateComparisonCard extends StatelessWidget {
  const MetadataUpdateComparisonCard({super.key, required this.submission});

  final CatalogSubmission submission;

  static const _labels = {
    'currentName': 'Name',
    'photos': 'Photos',
    'title': 'Title',
    'coverImagePath': 'Cover',
    'authorIds': 'Authors',
    'releaseDate': 'Release date',
    'isPublished': 'Release visibility',
    'additionalInfo': 'Additional information',
  };

  @override
  Widget build(BuildContext context) {
    final proposal = submission.retainedEntity;
    final before = _version(proposal['before']);
    final after = _version(proposal['after']);
    final current = _version(proposal['current']);
    final changedFields = proposal['changedFields'];
    final fields = _labels.keys.where(
      (key) => changedFields is List
          ? changedFields.contains(key)
          : after.containsKey(key),
    );
    final reason = proposal['reason'];
    final isAuthor =
        submission.entityType == CatalogSubmissionEntityType.authorUpdate;
    final subject = isAuthor ? 'author' : 'album';
    final theme = Theme.of(context);

    Widget version(String label, String key, Object? value) => DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            _value(context, key, value),
          ],
        ),
      ),
    );

    return Card(
      key: const ValueKey('metadata-update-comparison'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Compare $subject changes', style: theme.textTheme.titleLarge),
            if (reason is String && reason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Reason for update', style: theme.textTheme.labelLarge),
              SelectableText(reason),
            ],
            if (submission.isMetadataUpdateOutdated) ...[
              const SizedBox(height: 12),
              Card(
                key: const ValueKey('outdated-metadata-update-message'),
                color: theme.colorScheme.errorContainer,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    proposal['targetAvailable'] == false
                        ? 'The published $subject is unavailable.'
                        : 'The published $subject changed. Request a refreshed proposal before approving.',
                  ),
                ),
              ),
              if (current.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('View latest published data'),
                  children: [
                    for (final key in fields)
                      ListTile(
                        title: Text(_labels[key]!),
                        subtitle: _value(context, key, current[key]),
                      ),
                  ],
                ),
            ],
            for (final key in fields) ...[
              const SizedBox(height: 16),
              Text(_labels[key]!, style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, constraints) {
                  final original = version('Before', key, before[key]);
                  final proposed = version(
                    submission.status == CatalogSubmissionStatus.approved
                        ? 'Applied'
                        : 'Proposed',
                    key,
                    after[key],
                  );
                  if (constraints.maxWidth >= 520) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: original),
                        const SizedBox(width: 12),
                        Expanded(child: proposed),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [original, const SizedBox(height: 8), proposed],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  static Map<String, dynamic> _version(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : const {};

  Widget _value(BuildContext context, String key, Object? value) {
    if (value == null || value == '' || value is List && value.isEmpty) {
      return const Text('None');
    }
    switch (key) {
      case 'coverImagePath' when value is String:
        return AlbumCoverPreview(
          url: context.read<TracksStorage>().resolveAlbumCoverUrl(value),
          size: 96,
        );
      case 'photos' when value is List:
        final resolve = context.read<TracksStorage>().resolveAuthorPhotoUrl;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final path in value.whereType<String>())
              buildMediaImage(
                context,
                resolve(path),
                semanticLabel: 'Author photo',
                width: 96,
                height: 96,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.square(
                      dimension: 96,
                      child: Icon(Icons.broken_image_outlined),
                    ),
              ),
          ],
        );
      case 'isPublished':
        return Text(value == true ? 'Released' : 'Draft');
      case 'releaseDate' when value is String:
        final date = DateTime.tryParse(value);
        return Text(
          date == null
              ? value
              : MaterialLocalizations.of(context).formatCompactDate(date),
        );
      case 'authorIds' when value is List:
        return SelectableText(value.map((id) => 'Author #$id').join(', '));
      case 'additionalInfo' when value is List:
        return SelectableText(
          value
              .whereType<Map>()
              .map((item) {
                return [
                      item['title'],
                      item['text'],
                      item['provider'],
                      item['url'],
                    ]
                    .whereType<String>()
                    .where((text) => text.isNotEmpty)
                    .join('\n');
              })
              .join('\n\n'),
        );
      default:
        return SelectableText(value.toString());
    }
  }
}
