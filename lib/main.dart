import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'engine/platform_bridge.dart';
import 'engine/platforms.dart';
import 'engine/recon_engine.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF06060B),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const ReconApp());
}

class ReconColors {
  static const bg = Color(0xFF06060B);
  static const card = Color(0xFF0C0C14);
  static const border = Color(0xFF1A1A2E);
  static const text = Color(0xFFD6D6E2);
  static const dim = Color(0xFF777790);
  static const green = Color(0xFF00FF88);
  static const blue = Color(0xFF00AAFF);
  static const purple = Color(0xFF8855FF);
  static const red = Color(0xFFFF4466);
  static const orange = Color(0xFFFFAA00);
}

class ReconApp extends StatelessWidget {
  const ReconApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RECON OSINT v2.0',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: ReconColors.bg,
        colorScheme: const ColorScheme.dark(
          primary: ReconColors.green,
          secondary: ReconColors.blue,
          surface: ReconColors.card,
          error: ReconColors.red,
        ),
        cardColor: ReconColors.card,
        dividerColor: ReconColors.border,
      ),
      home: const ReconHomePage(),
    );
  }
}

class ReconHomePage extends StatefulWidget {
  const ReconHomePage({super.key});

  @override
  State<ReconHomePage> createState() => _ReconHomePageState();
}

class _ReconHomePageState extends State<ReconHomePage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _queryController = TextEditingController();
  final ScrollController _logScrollController = ScrollController();
  final ReconEngine _engine = ReconEngine();
  late final TabController _tabController;

  bool _enableWmn = true;
  bool _enableSherlock = true;
  bool _enableMaigret = true;
  int _maigretLimit = 500;
  bool _enableBlackbirdHolehe = true;
  bool _enableSpiderFoot = true;
  bool _strictTls = true;

  String _hibpKey = '';
  String _hunterKey = '';

  bool _scanning = false;
  int _progressPct = 0;
  String _progressMsg = 'Ready';
  String? _validationError;
  String _detectedType = 'username';
  String _activeCategory = 'All';

  final List<ScanLogEntry> _logs = [];
  ScanCancelToken? _cancelToken;
  ScanReport? _report;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _queryController.addListener(() {
      final text = _queryController.text.trim();
      final nextType = text.isEmpty ? 'username' : detectInputType(text);
      if (nextType != _detectedType || _validationError != null) {
        setState(() {
          _detectedType = nextType;
          _validationError = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _cancelToken?.cancel();
    _queryController.dispose();
    _logScrollController.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _startScan([String? overrideQuery]) async {
    if (overrideQuery != null) {
      _queryController.text = overrideQuery;
    }
    final raw = _queryController.text.trim();
    final err = validateTarget(raw);
    if (err != null) {
      setState(() => _validationError = err);
      return;
    }

    FocusScope.of(context).unfocus();
    final token = ScanCancelToken();
    setState(() {
      _cancelToken = token;
      _scanning = true;
      _validationError = null;
      _progressPct = 0;
      _progressMsg = 'Initializing 6-engine scan...';
      _logs.clear();
      _activeCategory = 'All';
    });

    final config = ScanConfig(
      enableBuiltin: true,
      enableWhatsMyName: _enableWmn,
      enableSherlock: _enableSherlock,
      enableMaigret: _enableMaigret,
      maigretLimit: _maigretLimit,
      enableBlackbirdHolehe: _enableBlackbirdHolehe,
      enableSpiderFootPassive: _enableSpiderFoot,
      strictTls: _strictTls,
      apiKeys: ApiKeysConfig(
        hibpApiKey: _hibpKey,
        hunterApiKey: _hunterKey,
      ),
    );

    try {
      final report = await _engine.fullScan(
        raw,
        config: config,
        cancelToken: token,
        onProgress: ({required percent, required message, log}) {
          if (!mounted) return;
          setState(() {
            _progressPct = percent;
            _progressMsg = message;
            if (log != null) {
              _logs.add(log);
              if (_logs.length > 500) {
                _logs.removeRange(0, _logs.length - 500);
              }
            }
          });
          if (log != null && _logScrollController.hasClients) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_logScrollController.hasClients) {
                _logScrollController.jumpTo(
                  _logScrollController.position.maxScrollExtent,
                );
              }
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _report = report;
        _scanning = false;
        _cancelToken = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _cancelToken = null;
        _logs.add(ScanLogEntry('[!] Scan error: $e', 'err'));
      });
    }
  }

  void _cancelScan() {
    _cancelToken?.cancel();
    setState(() => _progressMsg = 'Cancelling...');
  }

  void _cycleMaigretDepth() {
    const depths = [250, 500, 1500, 0];
    final idx = depths.indexOf(_maigretLimit);
    setState(() {
      _maigretLimit = depths[(idx + 1) % depths.length];
    });
  }

  Future<void> _openApiKeysDialog() async {
    final hibpCtrl = TextEditingController(text: _hibpKey);
    final hunterCtrl = TextEditingController(text: _hunterKey);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ReconColors.card,
        title: const Text(
          'Optional OSINT API Keys',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            color: ReconColors.green,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Optional keys for deeper SpiderFoot email modules. Kept in memory for this session only.',
              style: TextStyle(fontSize: 11.5, color: ReconColors.dim),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hibpCtrl,
              obscureText: true,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: const InputDecoration(
                labelText: 'HaveIBeenPwned API Key',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: hunterCtrl,
              obscureText: true,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              decoration: const InputDecoration(
                labelText: 'Hunter.io API Key',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _hibpKey = hibpCtrl.text.trim();
                _hunterKey = hunterCtrl.text.trim();
              });
              Navigator.of(ctx).pop();
              _showToast('API keys updated for session');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: ReconColors.green,
              foregroundColor: Colors.black,
            ),
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
    hibpCtrl.dispose();
    hunterCtrl.dispose();
  }

  Future<void> _openExternalUrl(String url) async {
    final ok = await PlatformBridge.openUrl(url);
    if (!ok && mounted) {
      _showToast('Could not open URL: $url');
    }
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    _showToast('$label copied to clipboard');
  }

  Future<void> _saveExport(String ext, String mimeType, String content) async {
    final report = _report;
    if (report == null) return;
    final safeTarget =
        report.target.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final filename = 'recon_$safeTarget.$ext';
    try {
      final saved = await PlatformBridge.saveExport(
        filename: filename,
        content: content,
        mimeType: mimeType,
      );
      if (mounted) _showToast('Saved to $saved');
    } catch (e) {
      if (mounted) _showToast('Export failed: $e');
    }
  }

  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        backgroundColor: ReconColors.card,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: NestedScrollView(
          headerSliverBuilder: (context, innerScrolled) => [
            SliverToBoxAdapter(child: _buildHeaderAndControls()),
          ],
          body: _report == null ? _buildWelcomeView() : _buildResultsSection(),
        ),
      ),
    );
  }

  Widget _buildHeaderAndControls() {
    final maigretLabel =
        _maigretLimit == 0 ? 'Maigret (All ~5K)' : 'Maigret (Top $_maigretLimit)';
    final hasKeys = _hibpKey.isNotEmpty || _hunterKey.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [
                    ReconColors.green,
                    ReconColors.blue,
                    ReconColors.purple,
                  ],
                ).createShader(bounds),
                child: const Text(
                  'RECON',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: ReconColors.green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: ReconColors.green.withValues(alpha: 0.35),
                  ),
                ),
                child: const Text(
                  'v2.0 FULL NATIVE',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    color: ReconColors.green,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: _scanning ? null : _openApiKeysDialog,
                tooltip: 'Optional API Keys (HIBP / Hunter.io)',
                icon: Icon(
                  Icons.key_rounded,
                  size: 20,
                  color: hasKeys ? ReconColors.green : ReconColors.dim,
                ),
              ),
            ],
          ),
          const Text(
            '6-ENGINE OSINT AGGREGATOR • MOTO EDGE 70 • ANDROID 16 ARM64',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 9.5,
              letterSpacing: 1.2,
              color: ReconColors.dim,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _queryController,
                  enabled: !_scanning,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _startScan(),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13.5,
                    color: ReconColors.text,
                  ),
                  decoration: InputDecoration(
                    hintText: 'username, email, domain, IP, URL, phone...',
                    hintStyle: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: ReconColors.dim,
                    ),
                    filled: true,
                    fillColor: ReconColors.card,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Center(
                        widthFactor: 1,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: ReconColors.blue.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _detectedType.toUpperCase(),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9,
                              color: ReconColors.blue,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: ReconColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: ReconColors.green),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _scanning ? _cancelScan : () => _startScan(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        _scanning ? ReconColors.red : ReconColors.green,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: Text(
                    _scanning ? 'STOP' : 'SCAN',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_validationError != null) ...[
            const SizedBox(height: 6),
            Text(
              _validationError!,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: ReconColors.red,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _engineChip('WMN (691)', _enableWmn, ReconColors.green, (v) {
                setState(() => _enableWmn = v);
              }),
              _engineChip('Sherlock (481)', _enableSherlock, ReconColors.green, (v) {
                setState(() => _enableSherlock = v);
              }),
              _engineChip(maigretLabel, _enableMaigret, ReconColors.purple, (v) {
                setState(() => _enableMaigret = v);
              }),
              if (_enableMaigret)
                ActionChip(
                  label: const Text('Depth ↻'),
                  labelStyle: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: ReconColors.purple,
                  ),
                  backgroundColor: ReconColors.purple.withValues(alpha: 0.1),
                  side: BorderSide(
                    color: ReconColors.purple.withValues(alpha: 0.35),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: _scanning ? null : _cycleMaigretDepth,
                ),
              _engineChip('Blackbird+Holehe', _enableBlackbirdHolehe, ReconColors.blue, (v) {
                setState(() => _enableBlackbirdHolehe = v);
              }),
              _engineChip('SpiderFoot Passive', _enableSpiderFoot, ReconColors.orange, (v) {
                setState(() => _enableSpiderFoot = v);
              }),
              _engineChip('Strict TLS', _strictTls, ReconColors.blue, (v) {
                setState(() => _strictTls = v);
              }),
            ],
          ),
          if (_scanning || _logs.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildProgressPanel(),
          ],
        ],
      ),
    );
  }

  Widget _engineChip(
    String label,
    bool selected,
    Color activeColor,
    ValueChanged<bool> onChanged,
  ) {
    return FilterChip(
      label: Text(label),
      labelStyle: TextStyle(
        fontFamily: 'monospace',
        fontSize: 10,
        color: selected ? activeColor : ReconColors.dim,
      ),
      selected: selected,
      onSelected: _scanning ? null : onChanged,
      backgroundColor: ReconColors.card,
      selectedColor: activeColor.withValues(alpha: 0.12),
      side: BorderSide(
        color: selected
            ? activeColor.withValues(alpha: 0.4)
            : ReconColors.border,
      ),
      checkmarkColor: activeColor,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildProgressPanel() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ReconColors.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ReconColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _progressMsg,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: ReconColors.green,
                  ),
                ),
              ),
              Text(
                '$_progressPct%',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: ReconColors.blue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _progressPct / 100.0,
              minHeight: 4,
              backgroundColor: ReconColors.border,
              valueColor: const AlwaysStoppedAnimation<Color>(ReconColors.green),
            ),
          ),
          if (_logs.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: _scanning ? 130 : 72,
              child: ListView.builder(
                controller: _logScrollController,
                itemCount: _logs.length,
                itemBuilder: (context, index) {
                  final entry = _logs[index];
                  final color = switch (entry.type) {
                    'found' => ReconColors.green,
                    'err' => ReconColors.orange,
                    _ => ReconColors.blue,
                  };
                  return Text(
                    entry.text,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      color: color,
                      height: 1.35,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWelcomeView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _sectionHeader('ALL 6 NATIVE ON-DEVICE ENGINES', ReconColors.green),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ReconColors.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ReconColors.border),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StatusLine('1. RECON Built-in APIs + Email', '57 NATIVE', true),
              SizedBox(height: 6),
              _StatusLine('2. WhatsMyName Dataset (24h cache)', '691 NATIVE', true),
              SizedBox(height: 6),
              _StatusLine('3. Sherlock Site Engine (data.json)', '481 NATIVE', true),
              SizedBox(height: 6),
              _StatusLine('4. Maigret Ranked Engine (18K DB)', '~5K ACTIVE', true),
              SizedBox(height: 6),
              _StatusLine('5. Blackbird Email/Meta + Holehe', 'NATIVE HTTP', true),
              SizedBox(height: 6),
              _StatusLine('6. SpiderFoot Passive (DNS/RDAP/Geo/Breach)', 'NATIVE OSINT', true),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _sectionHeader('INTEGRATED GITHUB REPOSITORIES (7)', ReconColors.blue),
        ...reconGitHubRepos.map(_buildRepoCard),
      ],
    );
  }

  Widget _buildResultsSection() {
    final report = _report!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _statBox('${report.checkedCount}', 'CHECKED', ReconColors.blue),
              const SizedBox(width: 6),
              _statBox('${report.found.length}', 'FOUND', ReconColors.green),
              const SizedBox(width: 6),
              _statBox('${report.notFound.length}', 'NONE', ReconColors.red),
              const SizedBox(width: 6),
              _statBox('${report.errors.length}', 'ERR', ReconColors.orange),
              const SizedBox(width: 6),
              _statBox('${report.variants.length}', 'VAR', ReconColors.purple),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: ReconColors.green,
          labelColor: ReconColors.green,
          unselectedLabelColor: ReconColors.dim,
          labelStyle: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
          tabs: [
            Tab(text: 'FOUND (${report.found.length})'),
            Tab(text: 'NOT FOUND (${report.notFound.length})'),
            Tab(text: 'VARIANTS (${report.variants.length})'),
            Tab(text: 'OSINT TOOLS (${report.crossReference.length})'),
            const Tab(text: 'EXPORT'),
            const Tab(text: 'REPOS (7)'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildFoundTab(report),
              _buildNotFoundTab(report),
              _buildVariantsTab(report),
              _buildToolsTab(report),
              _buildExportTab(report),
              ListView(
                padding: const EdgeInsets.all(16),
                children: reconGitHubRepos.map(_buildRepoCard).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statBox(String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: ReconColors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ReconColors.border),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 8.5,
                color: ReconColors.dim,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFoundTab(ScanReport report) {
    final cats = <String>[
      'All',
      ...{for (final r in report.found) r.category},
    ];
    final filtered = _activeCategory == 'All'
        ? report.found
        : report.found.where((r) => r.category == _activeCategory).toList();
    final high = filtered.where((r) => r.confidence >= 70).toList();
    final med =
        filtered.where((r) => r.confidence >= 40 && r.confidence < 70).toList();
    final low = filtered.where((r) => r.confidence < 40).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (cats.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: cats.map((cat) {
                final selected = cat == _activeCategory;
                return Padding(
                  padding: const EdgeInsets.only(right: 6, bottom: 10),
                  child: ChoiceChip(
                    label: Text(cat),
                    labelStyle: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      color: selected ? ReconColors.blue : ReconColors.dim,
                    ),
                    selected: selected,
                    onSelected: (_) => setState(() => _activeCategory = cat),
                    backgroundColor: ReconColors.card,
                    selectedColor: ReconColors.blue.withValues(alpha: 0.14),
                    side: BorderSide(
                      color: selected
                          ? ReconColors.blue.withValues(alpha: 0.4)
                          : ReconColors.border,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        if (filtered.isEmpty)
          _emptyCard('No matching accounts or intel found.')
        else ...[
          if (high.isNotEmpty) ...[
            _sectionHeader('HIGH PROBABILITY (${high.length})', ReconColors.green),
            ...high.map(_buildFoundCard),
          ],
          if (med.isNotEmpty) ...[
            _sectionHeader('MEDIUM PROBABILITY (${med.length})', ReconColors.orange),
            ...med.map(_buildFoundCard),
          ],
          if (low.isNotEmpty) ...[
            _sectionHeader('LOW PROBABILITY (${low.length})', ReconColors.dim),
            ...low.map(_buildFoundCard),
          ],
        ],
      ],
    );
  }

  Widget _buildFoundCard(ScanResult r) {
    final sources = r.source.split('+');
    final infoEntries = r.info.entries.where((e) {
      final k = e.key.toLowerCase();
      return !k.contains('avatar') &&
          !k.contains('icon') &&
          !k.contains('image') &&
          !k.contains('banner');
    }).toList();

    return InkWell(
      onTap: () => _openExternalUrl(r.profileUrl),
      onLongPress: () => _copyToClipboard(r.profileUrl, r.platform),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: ReconColors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ReconColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        r.platform,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: ReconColors.text,
                        ),
                      ),
                      _badge(r.category, ReconColors.blue),
                      ...sources.map((s) => _badge(s, ReconColors.green)),
                    ],
                  ),
                ),
                Text(
                  '${r.confidence.toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: ReconColors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              r.profileUrl,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: ReconColors.blue,
              ),
            ),
            if (infoEntries.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: infoEntries.map((e) {
                  final val = e.value.toString();
                  final shortVal =
                      val.length > 100 ? '${val.substring(0, 100)}...' : val;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: ReconColors.green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: ReconColors.green.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Text(
                      '${e.key}: $shortVal',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        color: Color(0xFF99FFBB),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNotFoundTab(ScanReport report) {
    final preview = report.notFound.take(300).toList();
    final hidden = report.notFound.length - preview.length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionHeader('NOT FOUND (${report.notFound.length})', ReconColors.red),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ReconColors.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ReconColors.border),
          ),
          child: preview.isEmpty
              ? const Text('None', style: TextStyle(color: ReconColors.dim))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: preview
                          .map(
                            (n) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.04),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                n,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10.5,
                                  color: ReconColors.dim,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    if (hidden > 0) ...[
                      const SizedBox(height: 10),
                      Text(
                        '+ $hidden more not-found sites (included in JSON export)',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          color: ReconColors.dim,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        if (report.errors.isNotEmpty) ...[
          const SizedBox(height: 16),
          _sectionHeader('ERRORS (${report.errors.length})', ReconColors.orange),
          ...report.errors.map(
            (e) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ReconColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: ReconColors.orange.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    e.platform,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: ReconColors.orange,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      e.error ?? 'HTTP ${e.statusCode ?? '?'}',
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        color: ReconColors.dim,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildVariantsTab(ScanReport report) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionHeader(
          'USERNAME VARIANTS (${report.variants.length})',
          ReconColors.purple,
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: ReconColors.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ReconColors.border),
          ),
          child: report.variants.isEmpty
              ? const Text(
                  'Variants apply to username and email targets.',
                  style: TextStyle(color: ReconColors.dim, fontSize: 12),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: report.variants.map((v) {
                    return ActionChip(
                      label: Text('@$v'),
                      labelStyle: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: Color(0xFFBBA3FF),
                      ),
                      backgroundColor:
                          ReconColors.purple.withValues(alpha: 0.12),
                      side: BorderSide(
                        color: ReconColors.purple.withValues(alpha: 0.3),
                      ),
                      onPressed: _scanning ? null : () => _startScan(v),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildToolsTab(ScanReport report) {
    final grouped = <String, List<CrossRefTool>>{};
    for (final t in report.crossReference) {
      grouped.putIfAbsent(t.category, () => []).add(t);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: grouped.entries.expand((entry) {
        return [
          _sectionHeader(entry.key.toUpperCase(), ReconColors.blue),
          ...entry.value.map(
            (t) => InkWell(
              onTap: () => _openExternalUrl(t.url),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ReconColors.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ReconColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.tool,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: ReconColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.url,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: ReconColors.blue,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ];
      }).toList(),
    );
  }

  Widget _buildExportTab(ScanReport report) {
    final jsonStr = report.toPrettyJson();
    final csvStr = report.toCsv();
    final txtStr = report.toTxt();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _sectionHeader('SAVE TO DOWNLOADS/RECON/', ReconColors.green),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _actionButton(
              'SAVE JSON',
              ReconColors.green,
              () => _saveExport('json', 'application/json', jsonStr),
            ),
            _actionButton(
              'SAVE CSV',
              ReconColors.blue,
              () => _saveExport('csv', 'text/csv', csvStr),
            ),
            _actionButton(
              'SAVE TXT',
              ReconColors.purple,
              () => _saveExport('txt', 'text/plain', txtStr),
            ),
            _actionButton(
              'SHARE TXT',
              ReconColors.orange,
              () => PlatformBridge.shareText(
                subject: 'RECON v2.0 Report: ${report.target}',
                text: txtStr,
              ),
            ),
            _actionButton(
              'COPY JSON',
              ReconColors.dim,
              () => _copyToClipboard(jsonStr, 'JSON report'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _sectionHeader('ENGINES & SOURCES USED', ReconColors.blue),
        _emptyCard(report.sources.join(' + ')),
        const SizedBox(height: 16),
        _sectionHeader('RAW JSON PREVIEW', ReconColors.dim),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ReconColors.card,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: ReconColors.border),
          ),
          child: SelectableText(
            jsonStr.length > 12000
                ? '${jsonStr.substring(0, 12000)}\n... (truncated in preview; full output saved via SAVE JSON)'
                : jsonStr,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 10.5,
              color: ReconColors.dim,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRepoCard(GitHubRepoInfo repo) {
    return InkWell(
      onTap: () => _openExternalUrl(repo.url),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: ReconColors.card,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: ReconColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    repo.repo,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: ReconColors.green,
                    ),
                  ),
                ),
                _badge(repo.language, ReconColors.blue),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              repo.role,
              style: const TextStyle(fontSize: 12, color: ReconColors.text),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _badge(repo.status, ReconColors.purple),
                _badge('License: ${repo.license}', ReconColors.dim),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Moto Edge 70: ${repo.androidMode}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                color: ReconColors.green,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.8,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 9.5,
          color: color,
        ),
      ),
    );
  }

  Widget _actionButton(String label, Color color, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.45)),
        backgroundColor: color.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    );
  }

  Widget _emptyCard(String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ReconColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ReconColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11.5,
          color: ReconColors.dim,
          height: 1.5,
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  final String label;
  final String value;
  final bool ok;

  const _StatusLine(this.label, this.value, this.ok);

  @override
  Widget build(BuildContext context) {
    final color = ok ? ReconColors.green : ReconColors.orange;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: ReconColors.text),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            value,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
