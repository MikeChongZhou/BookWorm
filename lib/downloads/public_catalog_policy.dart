/// Policy for publicly offered downloads, independent of private book imports.
/// Metadata cannot establish the contents of every third-party ebook; explicit
/// titles and adult classifications are excluded consistently at every entry.
class PublicCatalogPolicy {
  static const version = 1;
  static String _normalize(String value) {
    var text = value.toLowerCase();
    // Normalize full-width ASCII, punctuation, and common traditional variants.
    text = String.fromCharCodes(
      text.runes.map((r) => r >= 0xff01 && r <= 0xff5e ? r - 0xfee0 : r),
    );
    const variants = {
      '豔': '艳',
      '艶': '艳',
      '繡': '绣',
      '團': '团',
      '燈': '灯',
      '風': '风',
      '龍': '龙',
      '陽': '阳',
      '閨': '闺',
      '歡': '欢',
      '異': '异',
      '傳': '传',
      '話': '话',
      '續': '续',
      '樓': '楼',
      '夢': '梦',
      '蓮': '莲',
      '雲': '云',
      '寶': '宝',
      '鑒': '鉴',
      '鏡': '镜',
      '書': '书',
      '穢': '秽',
    };
    variants.forEach((from, to) => text = text.replaceAll(from, to));
    return text.replaceAll(RegExp(r'[^a-z0-9\u3400-\u9fff]'), '');
  }

  // Curated work families, including alternative editions and traditional names.
  static const _titles = [
    '金瓶梅',
    '肉蒲团',
    '玉蒲团',
    '灯草和尚',
    '绣榻野史',
    '如意君传',
    '龙阳逸史',
    '昭阳趣史',
    '玉妃媚史',
    '玉闺红',
    '怡情阵',
    '隔帘花影',
    '花影奇情传',
    '九尾龟',
    '九尾狐',
    '醋葫芦',
    '风流悟',
    '空空幻',
    '风流和尚',
    '隋炀帝艳史',
    '香艳丛书',
    '素娥篇',
    '弁而钗',
    '株林野史',
    '浪史',
    '春灯迷史',
    '浓情快史',
    '姑妄言',
    '僧尼孽海',
    '欢喜冤家',
    'fannyhill',
    'memoirsofawomanofpleasure',
    'theromanceoflust',
    'thelustfulturk',
    'teleny',
    'gamiani',
  ];
  // Stable upstream IDs prevent renamed listings of reviewed works reappearing.
  static const _wenshuogeIds = {
    '341',
    '433',
    '435',
    '440',
    '449',
    '452',
    '488',
    '489',
    '492',
    '503',
    '504',
    '507',
    '509',
    '515',
    '530',
    '2402',
    '3273',
    '10888',
    '10997',
    '10998',
    '11009',
    '11084',
    '11096',
    '11100',
    '11104',
    '11112',
    '11125',
    '11162',
    '11166',
    '11219',
    '11221',
    '11285',
    '11419',
    '11420',
    '11421',
    '11422',
    '11487',
  };
  static final _adultTitle = RegExp(
    r'色情|情色|艳情|淫秽|春宫|春宮|\b(?:pornography|pornographic|erotica|erotic fiction)\b',
    caseSensitive: false,
  );
  static final _adultSubject = RegExp(
    r'色情|情色|艳情|淫秽|\b(?:erotica|erotic fiction|pornography|pornographic)\b',
    caseSensitive: false,
  );
  // Do not match incidental mentions such as “竹的形色情状” or “禁止淫书”.
  static final _adultDescription = RegExp(
    r'(?:一部|是|为|為|属|屬|长篇|長篇|短篇|古代|古典|白话|白話|创作的|創作的)[^。；\n]{0,24}(?:色情|艳情|豔情|情色)(?:小说|小說|文学|文學|作品)|色情描写|色情描寫|色情成分|淫秽描写|淫穢描寫|性虐待之描述|\b(?:an? |explicit |hardcore )?(?:erotic novel|erotic fiction|pornographic novel)\b',
    caseSensitive: false,
  );

  static bool allows({
    required String title,
    String id = '',
    String url = '',
    String description = '',
    Iterable<String> subjects = const [],
  }) {
    if (id.startsWith('wenshuoge:') &&
        _wenshuogeIds.contains(id.substring('wenshuoge:'.length))) {
      return false;
    }
    String decoded;
    try {
      decoded = Uri.decodeFull(url);
    } on FormatException {
      decoded = url;
    }
    final uri = Uri.tryParse(decoded);
    if (uri != null &&
        [
          'github.com',
          'raw.githubusercontent.com',
          'api.github.com',
        ].contains(uri.host) &&
        uri.path.contains('/zhpelo/wenshuoge/')) {
      final match = RegExp(r'/ebookfiles/(\d+)(?:/|$)').firstMatch(uri.path);
      if (match != null && _wenshuogeIds.contains(match[1])) return false;
    }
    // Check each identity separately: no artificial matches across field edges.
    for (final identity in [title, decoded]) {
      final normalized = _normalize(identity);
      if (_titles.any(normalized.contains) || _adultTitle.hasMatch(identity)) {
        return false;
      }
    }
    if (subjects.any(_adultSubject.hasMatch)) return false;
    return !_adultDescription.hasMatch(description);
  }
}
