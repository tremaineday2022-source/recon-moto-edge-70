// Built-in RECON platform definitions, email checks, cross-reference links,
// and integrated GitHub repository metadata.

class PlatformSpec {
  final String name;
  final String category;
  final String urlTemplate;
  final String profileTemplate;
  final String method;
  final int okCode;
  final List<int> failCodes;
  final double reliability;
  final String? presentText;
  final String? absentText;
  final Map<String, String>? extract;
  final Map<String, String>? extractFirst;
  final bool hashEmail;

  const PlatformSpec({
    required this.name,
    required this.category,
    required this.urlTemplate,
    required this.profileTemplate,
    required this.method,
    this.okCode = 200,
    this.failCodes = const [404],
    required this.reliability,
    this.presentText,
    this.absentText,
    this.extract,
    this.extractFirst,
    this.hashEmail = false,
  });
}

class CrossRefTool {
  final String tool;
  final String url;
  final String category;

  const CrossRefTool({
    required this.tool,
    required this.url,
    required this.category,
  });

  Map<String, String> toJson() => {'tool': tool, 'url': url, 'cat': category};
}

class GitHubRepoInfo {
  final String repo;
  final String role;
  final String url;
  final String language;
  final String license;
  final String status;
  final String androidMode;

  const GitHubRepoInfo({
    required this.repo,
    required this.role,
    required this.url,
    required this.language,
    required this.license,
    required this.status,
    required this.androidMode,
  });
}

const String whatsMyNameUrl =
    'https://raw.githubusercontent.com/WebBreacher/WhatsMyName/main/wmn-data.json';

/// All 54 built-in platforms ported from togg53192-cmd/recon (recon_engine.py).
const List<PlatformSpec> builtinPlatforms = [
  PlatformSpec(
    name: 'GitHub',
    category: 'Developer',
    urlTemplate: 'https://api.github.com/users/{}',
    method: 'status',
    reliability: 0.98,
    profileTemplate: 'https://github.com/{}',
    extract: {
      'login': 'login',
      'name': 'name',
      'bio': 'bio',
      'public_repos': 'public_repos',
      'followers': 'followers',
      'following': 'following',
      'created_at': 'created_at',
      'blog': 'blog',
      'location': 'location',
      'company': 'company',
      'twitter_username': 'twitter_username',
      'email': 'email',
    },
  ),
  PlatformSpec(
    name: 'Reddit',
    category: 'Social',
    urlTemplate: 'https://www.reddit.com/user/{}/about.json',
    method: 'status',
    reliability: 0.95,
    profileTemplate: 'https://reddit.com/user/{}',
    extract: {
      'name': 'data.name',
      'created_utc': 'data.created_utc',
      'total_karma': 'data.total_karma',
      'comment_karma': 'data.comment_karma',
      'verified': 'data.verified',
    },
  ),
  PlatformSpec(
    name: 'Bluesky',
    category: 'Social',
    urlTemplate:
        'https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor={}.bsky.social',
    method: 'status',
    failCodes: [400, 404],
    reliability: 0.92,
    profileTemplate: 'https://bsky.app/profile/{}.bsky.social',
    extract: {
      'displayName': 'displayName',
      'description': 'description',
      'followersCount': 'followersCount',
      'followsCount': 'followsCount',
      'postsCount': 'postsCount',
      'createdAt': 'createdAt',
    },
  ),
  PlatformSpec(
    name: 'GitLab',
    category: 'Developer',
    urlTemplate: 'https://gitlab.com/api/v4/users?username={}',
    method: 'json_array_notempty',
    reliability: 0.95,
    profileTemplate: 'https://gitlab.com/{}',
    extractFirst: {
      'name': 'name',
      'username': 'username',
      'web_url': 'web_url',
      'created_at': 'created_at',
      'bio': 'bio',
    },
  ),
  PlatformSpec(
    name: 'Bitbucket',
    category: 'Developer',
    urlTemplate: 'https://api.bitbucket.org/2.0/users/{}',
    method: 'status',
    reliability: 0.95,
    profileTemplate: 'https://bitbucket.org/{}',
    extract: {
      'display_name': 'display_name',
      'created_on': 'created_on',
    },
  ),
  PlatformSpec(
    name: 'Dev.to',
    category: 'Developer',
    urlTemplate: 'https://dev.to/api/users/by_username?url={}',
    method: 'status',
    reliability: 0.95,
    profileTemplate: 'https://dev.to/{}',
    extract: {
      'name': 'name',
      'username': 'username',
      'joined_at': 'joined_at',
      'summary': 'summary',
    },
  ),
  PlatformSpec(
    name: 'HackerNews',
    category: 'Forums',
    urlTemplate: 'https://hacker-news.firebaseio.com/v0/user/{}.json',
    method: 'json_not_null',
    reliability: 0.98,
    profileTemplate: 'https://news.ycombinator.com/user?id={}',
    extract: {
      'created': 'created',
      'karma': 'karma',
      'about': 'about',
    },
  ),
  PlatformSpec(
    name: 'Chess.com',
    category: 'Gaming',
    urlTemplate: 'https://api.chess.com/pub/player/{}',
    method: 'status',
    reliability: 0.98,
    profileTemplate: 'https://chess.com/member/{}',
    extract: {
      'username': 'username',
      'name': 'name',
      'title': 'title',
      'followers': 'followers',
      'country': 'country',
      'joined': 'joined',
      'last_online': 'last_online',
      'status': 'status',
    },
  ),
  PlatformSpec(
    name: 'Lichess',
    category: 'Gaming',
    urlTemplate: 'https://lichess.org/api/user/{}',
    method: 'status',
    reliability: 0.98,
    profileTemplate: 'https://lichess.org/@/{}',
    extract: {
      'username': 'username',
      'createdAt': 'createdAt',
      'seenAt': 'seenAt',
      'count.all': 'count.all',
    },
  ),
  PlatformSpec(
    name: 'Imgur',
    category: 'Content',
    urlTemplate:
        'https://api.imgur.com/account/v1/accounts/{}?client_id=546c25a59c58ad7',
    method: 'status',
    reliability: 0.92,
    profileTemplate: 'https://imgur.com/user/{}',
    extract: {
      'bio': 'bio',
      'created_at': 'created_at',
    },
  ),
  PlatformSpec(
    name: 'Kick',
    category: 'Content',
    urlTemplate: 'https://kick.com/api/v1/channels/{}',
    method: 'status',
    reliability: 0.92,
    profileTemplate: 'https://kick.com/{}',
    extract: {
      'slug': 'slug',
      'verified': 'verified',
      'followers_count': 'followers_count',
    },
  ),
  PlatformSpec(
    name: 'Keybase',
    category: 'Security',
    urlTemplate: 'https://keybase.io/_/api/1.0/user/lookup.json?usernames={}',
    method: 'keybase',
    reliability: 0.95,
    profileTemplate: 'https://keybase.io/{}',
  ),
  PlatformSpec(
    name: 'Roblox',
    category: 'Gaming',
    urlTemplate:
        'https://auth.roblox.com/v1/usernames/validate?birthday=2000-01-01&context=Signup&username={}',
    method: 'roblox',
    reliability: 0.95,
    profileTemplate: 'https://www.roblox.com/search/users?keyword={}',
  ),
  PlatformSpec(
    name: 'Tumblr',
    category: 'Social',
    urlTemplate:
        'https://api.tumblr.com/v2/blog/{}.tumblr.com/info?api_key=HqRvlMkmhfl0jPpXbEhpKjOOydMTMciJZpSbYPJSuL0PZhhDtJ',
    method: 'status',
    reliability: 0.90,
    profileTemplate: 'https://{}.tumblr.com',
    extract: {
      'title': 'response.blog.title',
      'posts': 'response.blog.posts',
      'updated': 'response.blog.updated',
    },
  ),
  PlatformSpec(
    name: 'Disqus',
    category: 'Forums',
    urlTemplate:
        'https://disqus.com/api/3.0/users/details.json?user=username:{}&api_key=E8Uh5l5fHZ6gD8U3KycjAIAk46f68Zw7C6eW8WSjZvCLXebZ7p0r1yrYDrLilk2F',
    method: 'status',
    reliability: 0.88,
    profileTemplate: 'https://disqus.com/by/{}',
  ),
  PlatformSpec(
    name: 'Hugging Face',
    category: 'Developer',
    urlTemplate: 'https://huggingface.co/api/users/{}/overview',
    method: 'status',
    reliability: 0.95,
    profileTemplate: 'https://huggingface.co/{}',
  ),
  PlatformSpec(
    name: 'Twitter/X',
    category: 'Social',
    urlTemplate: 'https://x.com/{}',
    method: 'status',
    reliability: 0.65,
    profileTemplate: 'https://x.com/{}',
  ),
  PlatformSpec(
    name: 'Instagram',
    category: 'Social',
    urlTemplate: 'https://www.instagram.com/{}/',
    method: 'status',
    reliability: 0.55,
    profileTemplate: 'https://instagram.com/{}',
  ),
  PlatformSpec(
    name: 'TikTok',
    category: 'Social',
    urlTemplate: 'https://www.tiktok.com/@{}',
    method: 'status',
    reliability: 0.55,
    profileTemplate: 'https://tiktok.com/@{}',
  ),
  PlatformSpec(
    name: 'Pinterest',
    category: 'Social',
    urlTemplate: 'https://www.pinterest.com/{}/',
    method: 'status',
    reliability: 0.80,
    profileTemplate: 'https://pinterest.com/{}',
  ),
  PlatformSpec(
    name: 'YouTube',
    category: 'Content',
    urlTemplate: 'https://www.youtube.com/@{}',
    method: 'status',
    reliability: 0.70,
    profileTemplate: 'https://youtube.com/@{}',
  ),
  PlatformSpec(
    name: 'Medium',
    category: 'Content',
    urlTemplate: 'https://medium.com/@{}',
    method: 'status',
    failCodes: [404, 410],
    reliability: 0.78,
    profileTemplate: 'https://medium.com/@{}',
  ),
  PlatformSpec(
    name: 'Substack',
    category: 'Content',
    urlTemplate: 'https://{}.substack.com/',
    method: 'status',
    reliability: 0.85,
    profileTemplate: 'https://{}.substack.com',
  ),
  PlatformSpec(
    name: 'SoundCloud',
    category: 'Content',
    urlTemplate: 'https://soundcloud.com/{}',
    method: 'status',
    reliability: 0.88,
    profileTemplate: 'https://soundcloud.com/{}',
  ),
  PlatformSpec(
    name: 'Last.fm',
    category: 'Content',
    urlTemplate: 'https://www.last.fm/user/{}',
    method: 'status',
    reliability: 0.92,
    profileTemplate: 'https://last.fm/user/{}',
  ),
  PlatformSpec(
    name: 'Bandcamp',
    category: 'Content',
    urlTemplate: 'https://{}.bandcamp.com/',
    method: 'status',
    reliability: 0.82,
    profileTemplate: 'https://{}.bandcamp.com',
  ),
  PlatformSpec(
    name: 'Replit',
    category: 'Developer',
    urlTemplate: 'https://replit.com/@{}',
    method: 'status',
    reliability: 0.85,
    profileTemplate: 'https://replit.com/@{}',
  ),
  PlatformSpec(
    name: 'CodePen',
    category: 'Developer',
    urlTemplate: 'https://codepen.io/{}',
    method: 'status',
    reliability: 0.88,
    profileTemplate: 'https://codepen.io/{}',
  ),
  PlatformSpec(
    name: 'npm',
    category: 'Developer',
    urlTemplate: 'https://www.npmjs.com/~{}',
    method: 'status',
    reliability: 0.90,
    profileTemplate: 'https://npmjs.com/~{}',
  ),
  PlatformSpec(
    name: 'PyPI',
    category: 'Developer',
    urlTemplate: 'https://pypi.org/user/{}/',
    method: 'status',
    reliability: 0.90,
    profileTemplate: 'https://pypi.org/user/{}',
  ),
  PlatformSpec(
    name: 'Kaggle',
    category: 'Developer',
    urlTemplate: 'https://www.kaggle.com/{}',
    method: 'status',
    reliability: 0.80,
    profileTemplate: 'https://kaggle.com/{}',
  ),
  PlatformSpec(
    name: 'Behance',
    category: 'Creative',
    urlTemplate: 'https://www.behance.net/{}',
    method: 'status',
    reliability: 0.88,
    profileTemplate: 'https://behance.net/{}',
  ),
  PlatformSpec(
    name: 'Dribbble',
    category: 'Creative',
    urlTemplate: 'https://dribbble.com/{}',
    method: 'status',
    reliability: 0.88,
    profileTemplate: 'https://dribbble.com/{}',
  ),
  PlatformSpec(
    name: 'DeviantArt',
    category: 'Creative',
    urlTemplate: 'https://www.deviantart.com/{}',
    method: 'status',
    reliability: 0.82,
    profileTemplate: 'https://deviantart.com/{}',
  ),
  PlatformSpec(
    name: 'ArtStation',
    category: 'Creative',
    urlTemplate: 'https://www.artstation.com/users/{}/quick.json',
    method: 'status',
    reliability: 0.95,
    profileTemplate: 'https://artstation.com/{}',
  ),
  PlatformSpec(
    name: 'Unsplash',
    category: 'Creative',
    urlTemplate: 'https://unsplash.com/@{}',
    method: 'status',
    reliability: 0.82,
    profileTemplate: 'https://unsplash.com/@{}',
  ),
  PlatformSpec(
    name: 'Flickr',
    category: 'Creative',
    urlTemplate: 'https://www.flickr.com/people/{}/',
    method: 'status',
    reliability: 0.82,
    profileTemplate: 'https://flickr.com/people/{}',
  ),
  PlatformSpec(
    name: 'Gravatar',
    category: 'Identity',
    urlTemplate: 'https://en.gravatar.com/{}.json',
    method: 'status',
    reliability: 0.92,
    profileTemplate: 'https://gravatar.com/{}',
  ),
  PlatformSpec(
    name: 'Letterboxd',
    category: 'Forums',
    urlTemplate: 'https://letterboxd.com/{}/',
    method: 'status',
    reliability: 0.88,
    profileTemplate: 'https://letterboxd.com/{}',
  ),
  PlatformSpec(
    name: 'ProductHunt',
    category: 'Forums',
    urlTemplate: 'https://www.producthunt.com/@{}',
    method: 'status',
    reliability: 0.82,
    profileTemplate: 'https://producthunt.com/@{}',
  ),
  PlatformSpec(
    name: 'Patreon',
    category: 'Commerce',
    urlTemplate: 'https://www.patreon.com/{}',
    method: 'status',
    reliability: 0.85,
    profileTemplate: 'https://patreon.com/{}',
  ),
  PlatformSpec(
    name: 'BuyMeACoffee',
    category: 'Commerce',
    urlTemplate: 'https://buymeacoffee.com/{}',
    method: 'status',
    reliability: 0.85,
    profileTemplate: 'https://buymeacoffee.com/{}',
  ),
  PlatformSpec(
    name: 'Etsy',
    category: 'Commerce',
    urlTemplate: 'https://www.etsy.com/shop/{}',
    method: 'status',
    reliability: 0.78,
    profileTemplate: 'https://etsy.com/shop/{}',
  ),
  PlatformSpec(
    name: 'Fiverr',
    category: 'Commerce',
    urlTemplate: 'https://www.fiverr.com/{}',
    method: 'status',
    reliability: 0.78,
    profileTemplate: 'https://fiverr.com/{}',
  ),
  PlatformSpec(
    name: 'Linktree',
    category: 'Identity',
    urlTemplate: 'https://linktr.ee/{}',
    method: 'status',
    reliability: 0.85,
    profileTemplate: 'https://linktr.ee/{}',
  ),
  PlatformSpec(
    name: 'About.me',
    category: 'Identity',
    urlTemplate: 'https://about.me/{}',
    method: 'status',
    reliability: 0.82,
    profileTemplate: 'https://about.me/{}',
  ),
  PlatformSpec(
    name: 'MyAnimeList',
    category: 'Gaming',
    urlTemplate: 'https://myanimelist.net/profile/{}',
    method: 'status',
    reliability: 0.88,
    profileTemplate: 'https://myanimelist.net/profile/{}',
  ),
  PlatformSpec(
    name: 'VK',
    category: 'Social',
    urlTemplate: 'https://vk.com/{}',
    method: 'status',
    reliability: 0.70,
    profileTemplate: 'https://vk.com/{}',
  ),
  PlatformSpec(
    name: 'Mastodon',
    category: 'Social',
    urlTemplate: 'https://mastodon.social/@{}',
    method: 'status',
    reliability: 0.80,
    profileTemplate: 'https://mastodon.social/@{}',
  ),
  PlatformSpec(
    name: 'WordPress',
    category: 'Identity',
    urlTemplate: 'https://{}.wordpress.com/',
    method: 'status',
    reliability: 0.70,
    profileTemplate: 'https://{}.wordpress.com',
  ),
  PlatformSpec(
    name: 'Steam',
    category: 'Gaming',
    urlTemplate: 'https://steamcommunity.com/id/{}',
    method: 'text_absent',
    absentText: 'The specified profile could not be found',
    reliability: 0.88,
    profileTemplate: 'https://steamcommunity.com/id/{}',
  ),
  PlatformSpec(
    name: 'eBay',
    category: 'Commerce',
    urlTemplate: 'https://www.ebay.com/usr/{}',
    method: 'text_absent',
    absentText: 'The User ID you entered was not found',
    reliability: 0.80,
    profileTemplate: 'https://ebay.com/usr/{}',
  ),
  PlatformSpec(
    name: 'Telegram',
    category: 'Messaging',
    urlTemplate: 'https://t.me/{}',
    method: 'text_present',
    presentText: 'tgme_page_title',
    reliability: 0.78,
    profileTemplate: 'https://t.me/{}',
  ),
  PlatformSpec(
    name: 'Snapchat',
    category: 'Social',
    urlTemplate: 'https://www.snapchat.com/add/{}',
    method: 'text_present',
    presentText: 'userDisplayName',
    reliability: 0.80,
    profileTemplate: 'https://snapchat.com/add/{}',
  ),
];

/// Email-specific checks ported from recon_engine.py.
const List<PlatformSpec> emailPlatforms = [
  PlatformSpec(
    name: 'Gravatar (email)',
    category: 'Identity',
    urlTemplate: 'https://en.gravatar.com/{}.json',
    method: 'status',
    reliability: 0.95,
    profileTemplate: 'https://gravatar.com/{}',
    hashEmail: true,
    extract: {
      'displayName': 'entry.0.displayName',
      'aboutMe': 'entry.0.aboutMe',
      'preferredUsername': 'entry.0.preferredUsername',
      'currentLocation': 'entry.0.currentLocation',
    },
  ),
  PlatformSpec(
    name: 'GitHub (email)',
    category: 'Developer',
    urlTemplate: 'https://api.github.com/search/users?q={}+in:email',
    method: 'github_email',
    reliability: 0.90,
    profileTemplate: 'https://github.com/search?q={}&type=users',
  ),
  PlatformSpec(
    name: 'Spotify (signup check)',
    category: 'Content',
    urlTemplate:
        'https://spclient.wg.spotify.com/signup/public/v1/account?validate=1&email={}',
    method: 'spotify_email',
    reliability: 0.85,
    profileTemplate: 'https://open.spotify.com/',
  ),
];

List<CrossRefTool> buildCrossRefLinks(String target) {
  final encoded = Uri.encodeComponent(target);
  return [
    CrossRefTool(
      tool: 'WhatsMyName',
      url: 'https://whatsmyname.app/?q=$encoded',
      category: 'Username OSINT',
    ),
    const CrossRefTool(
      tool: 'DigitalFootprint',
      url: 'https://www.digitalfootprintcheck.com/free-checker.html',
      category: 'Username OSINT',
    ),
    CrossRefTool(
      tool: 'Epieos',
      url: 'https://epieos.com/?q=$encoded&t=username',
      category: 'Email/Username',
    ),
    const CrossRefTool(
      tool: 'breach.vip',
      url: 'https://breach.vip/',
      category: 'Breach DB',
    ),
    const CrossRefTool(
      tool: 'search.0t.rocks',
      url: 'https://search.0t.rocks/',
      category: 'Breach DB',
    ),
    const CrossRefTool(
      tool: 'OSINT Framework',
      url: 'https://osintframework.com/',
      category: 'Framework',
    ),
    const CrossRefTool(
      tool: 'ASINT Collection',
      url: 'https://start.me/p/b5Aow7/asint_collection',
      category: 'Framework',
    ),
    const CrossRefTool(
      tool: 'SpiderFoot',
      url: 'https://github.com/smicallef/spiderfoot',
      category: 'Framework',
    ),
    const CrossRefTool(
      tool: 'Blackbird',
      url: 'https://github.com/antoniaci/blackbird',
      category: 'Username OSINT',
    ),
    const CrossRefTool(
      tool: 'Maigret',
      url: 'https://github.com/soxoj/maigret',
      category: 'Username OSINT',
    ),
    CrossRefTool(
      tool: 'Google (exact)',
      url: 'https://www.google.com/search?q=%22$encoded%22',
      category: 'Search',
    ),
    CrossRefTool(
      tool: 'Google (social)',
      url:
          'https://www.google.com/search?q=%22$encoded%22+site:twitter.com+OR+site:instagram.com+OR+site:reddit.com+OR+site:github.com',
      category: 'Search',
    ),
    CrossRefTool(
      tool: 'Yandex',
      url: 'https://yandex.com/search/?text=%22$encoded%22',
      category: 'Search',
    ),
    CrossRefTool(
      tool: 'Wayback Machine',
      url: 'https://web.archive.org/web/*/$encoded*',
      category: 'Archives',
    ),
    CrossRefTool(
      tool: 'WhitePages',
      url: 'https://www.whitepages.com/name/$encoded',
      category: 'People Search',
    ),
    CrossRefTool(
      tool: 'PeekYou',
      url: 'https://www.peekyou.com/$encoded',
      category: 'People Search',
    ),
    const CrossRefTool(
      tool: 'HaveIBeenPwned',
      url: 'https://haveibeenpwned.com/',
      category: 'Security',
    ),
    const CrossRefTool(
      tool: 'IPLocation',
      url: 'https://iplocation.io/',
      category: 'IP OSINT',
    ),
  ];
}

const List<GitHubRepoInfo> reconGitHubRepos = [
  GitHubRepoInfo(
    repo: 'togg53192-cmd/recon',
    role: 'Core OSINT Aggregator (54 built-in + 3 email checks + deduplication)',
    url: 'https://github.com/togg53192-cmd/recon',
    language: 'Python / PowerShell',
    license: 'None specified',
    status: 'Active (63 stars, 13 forks)',
    androidMode: 'Native in v2.0.0 APK (54 platforms + 3 email checks)',
  ),
  GitHubRepoInfo(
    repo: 'WebBreacher/WhatsMyName',
    role: 'Username dataset (691 websites in wmn-data.json)',
    url: 'https://github.com/WebBreacher/WhatsMyName',
    language: 'JSON Dataset',
    license: 'Other (custom)',
    status: 'Archived Nov 2026 (3,078 stars)',
    androidMode: 'Native in v2.0.0 APK (live DB + 24h device cache)',
  ),
  GitHubRepoInfo(
    repo: 'sherlock-project/sherlock',
    role: 'Social media username hunter (481 sites, v0.16.2)',
    url: 'https://github.com/sherlock-project/sherlock',
    language: 'Python / JSON DB',
    license: 'MIT',
    status: 'Active (122,267 stars)',
    androidMode: 'Native in v2.0.0 APK (481 sites from data.json)',
  ),
  GitHubRepoInfo(
    repo: 'soxoj/maigret',
    role: 'Deep username dossier collector (18K DB / ~5K active sites, v0.6.7)',
    url: 'https://github.com/soxoj/maigret',
    language: 'Python / JSON DB',
    license: 'MIT',
    status: 'Active (41,791 stars)',
    androidMode: 'Native in v2.0.0 APK (ranked Top 250 / 500 / 1,500 / All)',
  ),
  GitHubRepoInfo(
    repo: 'antoniaci/blackbird',
    role: 'Username & email checker (formerly p1ngul1n0/blackbird)',
    url: 'https://github.com/antoniaci/blackbird',
    language: 'Python / JSON DB',
    license: 'None specified',
    status: 'Active (10,467 stars)',
    androidMode: 'Native in v2.0.0 APK (email-data.json + wmn-metadata.json)',
  ),
  GitHubRepoInfo(
    repo: 'megadose/holehe',
    role: 'Email-to-account registration checker',
    url: 'https://github.com/megadose/holehe',
    language: 'Python',
    license: 'GPL-3.0',
    status: 'Active (15,961 stars)',
    androidMode: 'Native in v2.0.0 APK (HTTP email registration checks)',
  ),
  GitHubRepoInfo(
    repo: 'smicallef/spiderfoot',
    role: 'Automated OSINT framework (DNS, RDAP, GeoIP, crt.sh, Breaches)',
    url: 'https://github.com/smicallef/spiderfoot',
    language: 'Python',
    license: 'MIT',
    status: 'Active (25,383 stars, v4.0)',
    androidMode: 'Native Passive OSINT in v2.0.0 APK (+ optional HIBP/Hunter keys)',
  ),
];
