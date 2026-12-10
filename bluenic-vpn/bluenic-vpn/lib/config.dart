// Central configuration for Bluenic VPN.

const String kAppName = 'Bluenic VPN';
const String kAppVersion = '1.0.0';
const String kWebsite = 'https://blunic.ir';
const String kFontFamily = 'Vazirmatn';

/// "owner/repo" of the GitHub repository that runs the collector workflow.
/// The build workflow injects it automatically (--dart-define=BLUENIC_REPO=...).
const String kRepo = String.fromEnvironment('BLUENIC_REPO');

/// The collector force-pushes its output to this branch (keeps main small).
const String kDataBranch = 'data';

/// Optional Iran-hosted mirror (works even when international sites are cut).
const String kDomesticMirror = 'https://blunic.ir/bluenic/pool.json';

const int kListSize = 10;
const int kTestConcurrency = 6;
const int kRefreshBudgetSeconds = 110;
const int kMaxPingMs = 4000;

/// Places the collector output can be fetched from, tried in parallel.
List<String> mirrorUrls(List<String> custom) {
  final out = <String>[];
  if (kRepo.contains('/')) {
    out.addAll(<String>[
      'https://cdn.jsdelivr.net/gh/$kRepo@$kDataBranch/pool.json',
      'https://fastly.jsdelivr.net/gh/$kRepo@$kDataBranch/pool.json',
      'https://gcore.jsdelivr.net/gh/$kRepo@$kDataBranch/pool.json',
      'https://testingcf.jsdelivr.net/gh/$kRepo@$kDataBranch/pool.json',
      'https://raw.githubusercontent.com/$kRepo/$kDataBranch/pool.json',
    ]);
  }
  out.add(kDomesticMirror);
  out.addAll(custom);
  return out;
}

/// Public aggregator lists used when no mirror answers.
/// Format: "owner/repo|branch|path". Dead entries are skipped automatically.
const List<String> kDirectLists = <String>[
  'barry-far/V2ray-Config|main|All_Configs_Sub.txt',
  'Epodonios/v2ray-configs|main|All_Configs_Sub.txt',
  'MatinGhanbari/v2ray-configs|main|subscriptions/v2ray/super-sub.txt',
  'mahdibland/V2RayAggregator|master|sub/sub_merge.txt',
  'soroushmirzaei/telegram-configs-collector|main|splitted/mixed',
  'ebrasha/free-v2ray-public-list|main|V2Ray-Config-By-EbraSha.txt',
  'Pawdroid/Free-servers|main|sub',
  'yebekhe/TelegramV2rayCollector|main|sub/normal/mix',
  'ermaozi/get_subscribe|main|subscribe/v2ray.txt',
  'Danialsamadi/v2go|main|AllConfigsSub.txt',
];

const List<String> kTelegramChannels = <String>[
  'v2ray_configs_pool',
  'DirectVPN',
  'v2rayngvpn',
  'mypremium98',
  'ConfigsHUB',
];

List<List<String>> directUrlVariants() {
  final out = <List<String>>[];
  for (final e in kDirectLists) {
    final p = e.split('|');
    final repo = p[0];
    final br = p[1];
    final path = p[2];
    out.add(<String>[
      'https://cdn.jsdelivr.net/gh/$repo@$br/$path',
      'https://fastly.jsdelivr.net/gh/$repo@$br/$path',
      'https://raw.githubusercontent.com/$repo/$br/$path',
    ]);
  }
  return out;
}
