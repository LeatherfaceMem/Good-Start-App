const supportedLanguages = {'hy', 'ru', 'en'};
const examGroups = {'ABC', 'DT'};
const examSections = {'psychological', 'law', 'traffic', 'vehicle', 'firstAid'};

/// Official source identity, independent of the translated wording or revision.
({String category, String language, int group})? officialGroupOf(
  Object? source,
) {
  if (source is! String) return null;
  final uri = Uri.tryParse(source);
  if (uri == null ||
      uri.scheme != 'https' ||
      !const {'roadpolice.am', 'www.roadpolice.am'}.contains(uri.host)) {
    return null;
  }
  final match = RegExp(r'^/exam/(abc|dt)/(hy|ru|en)/(10|[1-9])\.pdf$')
      .firstMatch(uri.path);
  if (match == null) return null;
  return (
    category: match[1]!.toUpperCase(),
    language: match[2]!,
    group: int.parse(match[3]!),
  );
}
