// ============================================================================
// 專案名稱：智慧財務管家 Ultra (Smart Finance Manager Ultra)
// 版權所有 © 2026 113W2068 郭日進 (輔英科技大學 資訊管理系)
// Copyright © 2026 113W2068 郭日進. All Rights Reserved.
// ============================================================================

import 'dart:convert';
import 'dart:math';
import 'package:device_preview/device_preview.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(
    DevicePreview(
      enabled: true,
      builder: (context) => const SmartFinanceApp(),
    ),
  );
}

class SmartFinanceApp extends StatefulWidget {
  const SmartFinanceApp({super.key});

  @override
  State<SmartFinanceApp> createState() => _SmartFinanceAppState();
}

class _SmartFinanceAppState extends State<SmartFinanceApp> {
  bool isDark = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      useInheritedMediaQuery: true,
      locale: DevicePreview.locale(context),
      builder: DevicePreview.appBuilder,
      debugShowCheckedModeBanner: false,
      title: '智慧財務管家 Ultra - 113W2068 郭日進',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFFE11D48),
        brightness: isDark ? Brightness.dark : Brightness.light,
      ),
      home: MainShell(
        isDark: isDark,
        onToggleTheme: () => setState(() => isDark = !isDark),
      ),
    );
  }
}

class TxItem {
  final String type;
  double amount;
  final String category;
  final String note;
  final String payMethod;
  final DateTime createdAt;

  TxItem({
    required this.type,
    required this.amount,
    required this.category,
    required this.note,
    required this.payMethod,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'amount': amount,
        'category': category,
        'note': note,
        'payMethod': payMethod,
        'createdAt': createdAt.toIso8601String(),
      };

  factory TxItem.fromJson(Map<String, dynamic> json) => TxItem(
        type: json['type'],
        amount: (json['amount'] as num).toDouble(),
        category: json['category'],
        note: json['note'] ?? '',
        payMethod: json['payMethod'] ?? '💵 現金',
        createdAt: DateTime.parse(json['createdAt']),
      );
}

class MainShell extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;

  const MainShell({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int navIndex = 0;
  List<TxItem> txList = [];
  List<TxItem> batchList = [];
  double monthlyBudget = 0;
  double goalTarget = 10000;
  double goalSaved = 0;
  double goalPending = 0;

  String selectedType = '支出';
  String selectedCat = '餐飲';
  String payMethod = '💵 現金';
  bool batchQuickMode = false;
  final TextEditingController amountCtrl = TextEditingController();
  final TextEditingController noteCtrl = TextEditingController();

  String filterType = '全部';
  bool sortHighFirst = false;
  String searchQuery = '';

  final List<String> expCats = ['餐飲', '交通', '學習', '娛樂', '購物', '居家', '醫療', '其他'];
  final List<String> incCats = ['薪資', '零用錢', '獎學金', '接案', '投資', '其他'];
  final Set<String> needCats = {'餐飲', '交通', '學習', '居家', '醫療'};

  final List<Color> chartColors = const [
    Color(0xFFE11D48),
    Color(0xFF4F46E5),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFF06B6D4),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF64748B),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final rawTx = prefs.getString('txList');
    if (rawTx != null) {
      final decoded = jsonDecode(rawTx) as List;
      txList = decoded.map((e) => TxItem.fromJson(e)).toList();
    }
    setState(() {
      monthlyBudget = prefs.getDouble('budget') ?? 0;
      goalTarget = prefs.getDouble('goalTarget') ?? 10000;
      goalSaved = prefs.getDouble('goalSaved') ?? 0;
    });
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('txList', jsonEncode(txList.map((e) => e.toJson()).toList()));
    await prefs.setDouble('budget', monthlyBudget);
    await prefs.setDouble('goalTarget', goalTarget);
    await prefs.setDouble('goalSaved', goalSaved);
  }

  double get monthIncome =>
      txList.where((e) => e.type == '收入').fold(0.0, (s, e) => s + e.amount);

  double get monthExpense =>
      txList.where((e) => e.type == '支出').fold(0.0, (s, e) => s + e.amount);

  List<double> _parseMultiAmounts(String raw) {
    final normalized = raw.replaceAll('+', ',').replaceAll('，', ',').replaceAll(' ', '');
    final result = <double>[];
    for (final part in normalized.split(',')) {
      final val = double.tryParse(part);
      if (val != null && val > 0) {
        result.add(val);
      }
    }
    return result;
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  void _checkBudgetAlert() {
    if (monthlyBudget <= 0) return;
    final ratio = monthExpense / monthlyBudget;
    if (ratio > 1.0) {
      _showSnack('⚠️ 本月支出已超出預算（${(ratio * 100).round()}%）！');
    } else if (ratio >= 0.8) {
      _showSnack('⚡ 預算警戒：已使用 ${(ratio * 100).round()}%');
    }
  }

  void _saveDirect() {
    final amounts = _parseMultiAmounts(amountCtrl.text);
    if (amounts.isEmpty) {
      _showSnack('請輸入有效金額（支援 100+50+30 或 120, 80）');
      return;
    }
    setState(() {
      for (final amt in amounts) {
        txList.insert(
          0,
          TxItem(
            type: selectedType,
            amount: amt,
            category: selectedCat,
            note: noteCtrl.text.trim(),
            payMethod: payMethod,
            createdAt: DateTime.now(),
          ),
        );
      }
      amountCtrl.clear();
      noteCtrl.clear();
      navIndex = 0;
    });
    _saveData();
    _showSnack('✅ 已成功儲存 ${amounts.length} 筆紀錄！');
    if (selectedType == '支出') _checkBudgetAlert();
  }

  void _addToBatch() {
    final amounts = _parseMultiAmounts(amountCtrl.text);
    if (amounts.isEmpty) {
      _showSnack('請輸入有效金額再加入待存清單');
      return;
    }
    setState(() {
      for (final amt in amounts) {
        batchList.add(
          TxItem(
            type: selectedType,
            amount: amt,
            category: selectedCat,
            note: noteCtrl.text.trim(),
            payMethod: payMethod,
            createdAt: DateTime.now(),
          ),
        );
      }
      amountCtrl.clear();
      noteCtrl.clear();
    });
    _showSnack('📦 已加入 ${amounts.length} 筆至待存清單');
  }

  void _commitBatch() {
    if (batchList.isEmpty) return;
    final count = batchList.length;
    setState(() {
      for (final item in batchList) {
        txList.insert(0, item);
      }
      batchList.clear();
      navIndex = 0;
    });
    _saveData();
    _showSnack('✅ 已一次儲存 $count 筆收支紀錄！');
    _checkBudgetAlert();
  }

  void _quickPreset(String type, double amt, String cat, String note) {
    if (batchQuickMode) {
      setState(() {
        batchList.add(
          TxItem(
            type: type,
            amount: amt,
            category: cat,
            note: note,
            payMethod: payMethod,
            createdAt: DateTime.now(),
          ),
        );
      });
      _showSnack('⚡ 已連點加入：$note NT\$ ${amt.toInt()}');
    } else {
      setState(() {
        selectedType = type;
        selectedCat = cat;
        amountCtrl.text = amt.toInt().toString();
        noteCtrl.text = note;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHomeTab(),
      _buildRecordsTab(),
      _buildAddTab(),
      _buildGoalsTab(),
      _buildToolsTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('💎 智慧財務管家 Ultra', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            Text('© 2026 113W2068 郭日進 · 個人專題作品', style: TextStyle(fontSize: 11)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '切換日/夜間模式',
            icon: Icon(widget.isDark ? Icons.wb_sunny : Icons.nightlight_round),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: pages[navIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: navIndex,
        onDestinationSelected: (i) => setState(() => navIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: '總覽'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: '明細'),
          NavigationDestination(icon: Icon(Icons.add_circle_outline), selectedIcon: Icon(Icons.add_circle), label: '記帳'),
          NavigationDestination(icon: Icon(Icons.savings_outlined), selectedIcon: Icon(Icons.savings), label: '目標'),
          NavigationDestination(icon: Icon(Icons.build_outlined), selectedIcon: Icon(Icons.build), label: '工具'),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    final balance = monthIncome - monthExpense;
    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
    final remainDays = max(1, daysInMonth - now.day);

    final catMap = <String, double>{};
    double needSum = 0;
    for (final tx in txList.where((e) => e.type == '支出')) {
      catMap[tx.category] = (catMap[tx.category] ?? 0) + tx.amount;
      if (needCats.contains(tx.category)) needSum += tx.amount;
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFBE185D), Color(0xFFE11D48)]),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            children: [
              const Text('💳 本月可用結餘', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 4),
              Text(
                'NT\$ ${balance.toInt()}',
                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      const Text('📥 本月總收入', style: TextStyle(color: Color(0xFFA7F3D0), fontSize: 12)),
                      Text('NT\$ ${monthIncome.toInt()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  Column(
                    children: [
                      const Text('📤 本月總支出', style: TextStyle(color: Color(0xFFFECDD3), fontSize: 12)),
                      Text('NT\$ ${monthExpense.toInt()}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  monthlyBudget <= 0
                      ? '🎯 尚未設定月預算（前往「工具」設定）'
                      : '🎯 月預算 NT\$ ${monthlyBudget.toInt()}｜剩餘 NT\$ ${(monthlyBudget - monthExpense).toInt()}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: monthlyBudget <= 0 ? 0 : (monthExpense / monthlyBudget).clamp(0.0, 1.0),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(6),
                ),
                const SizedBox(height: 8),
                Text(
                  monthlyBudget <= 0
                      ? '💡 設定預算後自動計算每日安全花費額度'
                      : '💡 本月剩 $remainDays 天｜每日安全額度：NT\$ ${max(0, ((monthlyBudget - monthExpense) / remainDays).round())}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('📊 支出結構分析', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 200,
                  child: CustomPaint(
                    size: const Size(double.infinity, 200),
                    painter: DonutChartPainter(
                      catMap: catMap,
                      total: monthExpense,
                      colors: chartColors,
                      isDark: widget.isDark,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (catMap.isEmpty)
                  const Center(child: Text('尚無支出資料，點擊下方「記帳」開始記錄'))
                else
                  ...catMap.entries.toList().asMap().entries.map((entry) {
                    final idx = entry.key;
                    final cat = entry.value.key;
                    final val = entry.value.value;
                    final pct = monthExpense > 0 ? (val / monthExpense * 100).round() : 0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          CircleAvatar(radius: 5, backgroundColor: chartColors[idx % chartColors.length]),
                          const SizedBox(width: 8),
                          Expanded(child: Text(cat)),
                          Text('$pct%  NT\$ ${val.toInt()}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🧭 消費結構（必要 vs 彈性）', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  monthExpense == 0
                      ? '記帳後自動分析必要支出比例'
                      : '必要支出 ${(needSum / monthExpense * 100).round()}%（NT\$ ${needSum.toInt()}） vs 彈性消費 ${((monthExpense - needSum) / monthExpense * 100).round()}%（NT\$ ${(monthExpense - needSum).toInt()}）',
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Center(
          child: Text(
            'Copyright © 2026 113W2068 郭日進. All Rights Reserved.',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildRecordsTab() {
    var filtered = txList.where((tx) {
      final matchType = filterType == '全部' || tx.type == filterType;
      final matchSearch = searchQuery.isEmpty ||
          tx.category.contains(searchQuery) ||
          tx.note.contains(searchQuery) ||
          tx.payMethod.contains(searchQuery);
      return matchType && matchSearch;
    }).toList();

    if (sortHighFirst) {
      filtered.sort((a, b) => b.amount.compareTo(a.amount));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Column(
            children: [
              Row(
                children: [
                  for (final t in ['全部', '支出', '收入'])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(t),
                        selected: filterType == t,
                        onSelected: (_) => setState(() => filterType = t),
                      ),
                    ),
                  const Spacer(),
                  ActionChip(
                    label: Text(sortHighFirst ? '💰 金額高→低' : '🕒 最新優先'),
                    onPressed: () => setState(() => sortHighFirst = !sortHighFirst),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(
                  hintText: '搜尋分類、備註或支付方式...',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => searchQuery = v.trim()),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('找不到符合條件的紀錄'))
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final item = filtered[i];
                    final isInc = item.type == '收入';
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isInc ? Colors.green.shade100 : const Color(0xFFFFE4E6),
                        child: Text(isInc ? '💰' : '💸'),
                      ),
                      title: Text('${item.category} ${item.note.isNotEmpty ? "· ${item.note}" : ""}'),
                      subtitle: Text('${item.payMethod} · ${item.createdAt.month}/${item.createdAt.day} ${item.createdAt.hour}:${item.createdAt.minute.toString().padLeft(2, '0')}'),
                      trailing: Text(
                        '${isInc ? "+" : "-"}NT\$ ${item.amount.toInt()}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: isInc ? Colors.green : const Color(0xFFE11D48),
                        ),
                      ),
                      onLongPress: () {
                        setState(() => txList.remove(item));
                        _saveData();
                        _showSnack('🗑 已刪除此筆紀錄');
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAddTab() {
    final currentCats = selectedType == '支出' ? expCats : incCats;
    if (!currentCats.contains(selectedCat)) selectedCat = currentCats.first;

    final batchSum = batchList.fold(0.0, (s, e) => s + e.amount);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: '支出', label: Text('💸 支出')),
            ButtonSegment(value: '收入', label: Text('💰 收入')),
          ],
          selected: {selectedType},
          onSelectionChanged: (val) => setState(() {
            selectedType = val.first;
            selectedCat = (selectedType == '支出' ? expCats : incCats).first;
          }),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('⚡ 常用金額快捷：', style: TextStyle(fontSize: 12)),
            FilterChip(
              label: Text(batchQuickMode ? '⚡ 連點入列：開' : '⚡ 連點入列：關'),
              selected: batchQuickMode,
              onSelected: (v) => setState(() => batchQuickMode = v),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: selectedType == '支出'
              ? [
                  ActionChip(label: const Text('🍱 午餐 \$100'), onPressed: () => _quickPreset('支出', 100, '餐飲', '午餐')),
                  ActionChip(label: const Text('🧋 飲料 \$50'), onPressed: () => _quickPreset('支出', 50, '餐飲', '飲料')),
                  ActionChip(label: const Text('🚇 交通 \$30'), onPressed: () => _quickPreset('支出', 30, '交通', '捷運/公車')),
                  ActionChip(label: const Text('🛒 日用 \$200'), onPressed: () => _quickPreset('支出', 200, '購物', '日用品')),
                ]
              : [
                  ActionChip(label: const Text('💼 薪資 \$30K'), onPressed: () => _quickPreset('收入', 30000, '薪資', '月薪')),
                  ActionChip(label: const Text('👛 零用 \$5000'), onPressed: () => _quickPreset('收入', 5000, '零用錢', '生活費')),
                  ActionChip(label: const Text('🎓 獎學金 \$10K'), onPressed: () => _quickPreset('收入', 10000, '獎學金', '獎學金')),
                ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: amountCtrl,
          decoration: const InputDecoration(
            labelText: '金額（單筆 120，或多筆 100+50+30）',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: selectedCat,
          decoration: const InputDecoration(labelText: '分類', border: OutlineInputBorder()),
          items: currentCats.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
          onChanged: (v) => setState(() => selectedCat = v!),
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: '💵 現金', label: Text('💵 現金')),
            ButtonSegment(value: '💳 刷卡/行動', label: Text('💳 行動支付')),
            ButtonSegment(value: '🏦 轉帳', label: Text('🏦 轉帳')),
          ],
          selected: {payMethod},
          onSelectionChanged: (v) => setState(() => payMethod = v.first),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: noteCtrl,
          decoration: const InputDecoration(labelText: '備註（選填）', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addToBatch,
                icon: const Icon(Icons.playlist_add),
                label: const Text('加入待存清單'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _saveDirect,
                icon: const Icon(Icons.save),
                label: const Text('立即儲存'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '📦 待批次儲存清單（共 ${batchList.length} 筆｜小計 NT\$ ${batchSum.toInt()}）',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                if (batchList.isEmpty)
                  const Text('尚未加入任何待存項目', style: TextStyle(fontSize: 12, color: Colors.grey))
                else
                  ...batchList.asMap().entries.map((e) => ListTile(
                        dense: true,
                        title: Text('${e.value.type} · ${e.value.category}  NT\$ ${e.value.amount.toInt()}'),
                        subtitle: Text('${e.value.note} (${e.value.payMethod})'),
                        trailing: IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => batchList.removeAt(e.key)),
                        ),
                      )),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: batchList.isEmpty ? null : _commitBatch,
                        child: Text('✅ 一次儲存全部（${batchList.length} 筆）'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => setState(() => batchList.clear()),
                      child: const Text('清空'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGoalsTab() {
    final pct = goalTarget > 0 ? (goalSaved / goalTarget).clamp(0.0, 1.0) : 0.0;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🎯 夢想儲蓄存錢筒', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text('已存 NT\$ ${goalSaved.toInt()} / 目標 NT\$ ${goalTarget.toInt()}（${(pct * 100).round()}%）'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: pct, minHeight: 12, borderRadius: BorderRadius.circular(8)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [100, 500, 1000]
                      .map((amt) => ActionChip(
                            label: Text('+\$$amt'),
                            onPressed: () => setState(() => goalPending += amt),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 10),
                Text('🧾 待存入累積：NT\$ ${goalPending.toInt()}', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: goalPending <= 0
                            ? null
                            : () {
                                setState(() {
                                  goalSaved += goalPending;
                                  goalPending = 0;
                                });
                                _saveData();
                                _showSnack('🐷 已成功存入夢想基金！');
                              },
                        child: Text('✅ 確認一次存入（NT\$ ${goalPending.toInt()}）'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => goalPending = 0),
                      child: const Text('歸零'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildToolsTab() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        ListTile(
          leading: const Icon(Icons.track_changes),
          title: const Text('🎯 設定每月預算上限'),
          subtitle: Text(monthlyBudget > 0 ? '目前預算：NT\$ ${monthlyBudget.toInt()}' : '尚未設定'),
          onTap: () => _showInputDialog('設定月預算（NT\$）', (val) {
            final numVal = double.tryParse(val);
            if (numVal != null && numVal > 0) {
              setState(() => monthlyBudget = numVal);
              _saveData();
            }
          }),
        ),
        ListTile(
          leading: const Icon(Icons.flag),
          title: const Text('🏆 修改儲蓄目標金額'),
          subtitle: Text('目前目標：NT\$ ${goalTarget.toInt()}'),
          onTap: () => _showInputDialog('設定儲蓄目標（NT\$）', (val) {
            final numVal = double.tryParse(val);
            if (numVal != null && numVal > 0) {
              setState(() => goalTarget = numVal);
              _saveData();
            }
          }),
        ),
        ListTile(
          leading: const Icon(Icons.delete_forever, color: Colors.red),
          title: const Text('🗑 清除本月全部紀錄', style: TextStyle(color: Colors.red)),
          onTap: () {
            setState(() => txList.clear());
            _saveData();
            _showSnack('已清空全部紀錄');
          },
        ),
        const Divider(height: 24),
        const ListTile(
          leading: Icon(Icons.verified_user, color: Color(0xFFE11D48)),
          title: Text('© 2026 113W2068 郭日進', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('輔英科技大學 資訊管理系｜個人開發專題作品\nAll Rights Reserved.'),
        ),
      ],
    );
  }

  void _showInputDialog(String title, void Function(String) onConfirm) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, keyboardType: TextInputType.number),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            onPressed: () {
              onConfirm(ctrl.text);
              Navigator.pop(context);
            },
            child: const Text('確定'),
          ),
        ],
      ),
    );
  }
}

class DonutChartPainter extends CustomPainter {
  final Map<String, double> catMap;
  final double total;
  final List<Color> colors;
  final bool isDark;

  DonutChartPainter({
    required this.catMap,
    required this.total,
    required this.colors,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) * 0.42;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.42;

    if (total <= 0 || catMap.isEmpty) {
      paint.color = Colors.grey.withOpacity(0.25);
      canvas.drawCircle(center, radius * 0.78, paint);
    } else {
      double startAngle = -pi / 2;
      int i = 0;
      for (final entry in catMap.entries) {
        final sweep = (entry.value / total) * 2 * pi;
        paint.color = colors[i % colors.length];
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius * 0.78),
          startAngle,
          sweep,
          false,
          paint,
        );
        startAngle += sweep;
        i++;
      }
    }

    final textPainter = TextPainter(
      text: TextSpan(
        text: '本月總支出\nNT\$ ${total.toInt()}',
        style: TextStyle(
          color: isDark ? Colors.white : Colors.black87,
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();

    textPainter.paint(
      canvas,
      Offset(center.dx - textPainter.width / 2, center.dy - textPainter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
