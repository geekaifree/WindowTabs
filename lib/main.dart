import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

void main() {
  runApp(const WindowTabsApp());
}

class WindowTabsApp extends StatelessWidget {
  const WindowTabsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '窗口标签管理',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF9C27B0)),
        useMaterial3: true,
      ),
      home: const WindowTabsHome(),
    );
  }
}

class WindowInfo {
  String appName;
  String title;
  int x;
  int y;
  int width;
  int height;

  WindowInfo({
    required this.appName,
    required this.title,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  Map<String, dynamic> toJson() => {
    'appName': appName,
    'title': title,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };

  factory WindowInfo.fromJson(Map<String, dynamic> json) => WindowInfo(
    appName: json['appName'] ?? '',
    title: json['title'] ?? '',
    x: json['x'] ?? 0,
    y: json['y'] ?? 0,
    width: json['width'] ?? 800,
    height: json['height'] ?? 600,
  );
}

class WindowLayout {
  String name;
  List<WindowInfo> windows;
  DateTime savedAt;

  WindowLayout({
    required this.name,
    required this.windows,
    required this.savedAt,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'windows': windows.map((w) => w.toJson()).toList(),
    'savedAt': savedAt.toIso8601String(),
  };

  factory WindowLayout.fromJson(Map<String, dynamic> json) => WindowLayout(
    name: json['name'] ?? '',
    windows: (json['windows'] as List? ?? []).map((w) => WindowInfo.fromJson(w)).toList(),
    savedAt: DateTime.tryParse(json['savedAt'] ?? '') ?? DateTime.now(),
  );
}

class WindowTabsHome extends StatefulWidget {
  const WindowTabsHome({super.key});

  @override
  State<WindowTabsHome> createState() => _WindowTabsHomeState();
}

class _WindowTabsHomeState extends State<WindowTabsHome> {
  List<WindowInfo> _windows = [];
  List<WindowLayout> _savedLayouts = [];
  bool _isLoading = false;
  String _statusMessage = '';
  final TextEditingController _layoutNameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSavedLayouts();
    _refreshWindows();
  }

  @override
  void dispose() {
    _layoutNameController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedLayouts() async {
    final dir = Directory('${Platform.environment['HOME']}/Library/Application Support/WindowTabs');
    final file = File('${dir.path}/layouts.json');
    if (await file.exists()) {
      try {
        final content = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(content);
        setState(() {
          _savedLayouts = jsonList.map((j) => WindowLayout.fromJson(j)).toList();
        });
      } catch (e) {
        // ignore
      }
    }
  }

  Future<void> _saveLayoutsToFile() async {
    final dir = Directory('${Platform.environment['HOME']}/Library/Application Support/WindowTabs');
    await dir.create(recursive: true);
    final file = File('${dir.path}/layouts.json');
    final jsonList = _savedLayouts.map((l) => l.toJson()).toList();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(jsonList));
  }

  Future<void> _refreshWindows() async {
    setState(() {
      _isLoading = true;
      _statusMessage = '正在获取窗口列表...';
    });

    try {
      final result = await Process.run('osascript', [
        '-e',
        'tell application "System Events" to get {name, position, size} of every window of every process'
      ]);

      if (result.exitCode == 0) {
        final output = result.stdout.toString().trim();
        final windows = _parseWindowList(output);
        setState(() {
          _windows = windows;
          _isLoading = false;
          _statusMessage = '找到 ${windows.length} 个窗口';
        });
      } else {
        setState(() {
          _isLoading = false;
          _statusMessage = '获取失败: ${result.stderr}';
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _statusMessage = '获取失败: $e';
      });
    }
  }

  List<WindowInfo> _parseWindowList(String output) {
    final List<WindowInfo> windows = [];
    final lines = output.split('\n');
    for (var line in lines) {
      line = line.trim();
      if (line.isEmpty) continue;
      // Simple parsing - each line might have app name and window info
      final parts = line.split(',');
      if (parts.length >= 5) {
        try {
          windows.add(WindowInfo(
            appName: parts[0].trim(),
            title: parts.length > 1 ? parts[1].trim() : '',
            x: int.tryParse(parts[2].trim()) ?? 0,
            y: int.tryParse(parts[3].trim()) ?? 0,
            width: int.tryParse(parts[4].trim()) ?? 800,
            height: parts.length > 5 ? (int.tryParse(parts[5].trim()) ?? 600) : 600,
          ));
        } catch (e) {
          // skip unparseable lines
        }
      }
    }
    return windows;
  }

  Future<void> _moveWindow(WindowInfo window, int x, int y) async {
    final script = '''
tell application "System Events"
  tell process "${window.appName}"
    set position of window 1 to {$x, $y}
  end tell
end tell
''';
    try {
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode == 0) {
        setState(() {
          window.x = x;
          window.y = y;
          _statusMessage = '已移动窗口: ${window.title}';
        });
      } else {
        setState(() => _statusMessage = '移动失败: ${result.stderr}');
      }
    } catch (e) {
      setState(() => _statusMessage = '移动失败: $e');
    }
  }

  Future<void> _resizeWindow(WindowInfo window, int width, int height) async {
    final script = '''
tell application "System Events"
  tell process "${window.appName}"
    set size of window 1 to {$width, $height}
  end tell
end tell
''';
    try {
      final result = await Process.run('osascript', ['-e', script]);
      if (result.exitCode == 0) {
        setState(() {
          window.width = width;
          window.height = height;
          _statusMessage = '已调整大小: ${window.title}';
        });
      } else {
        setState(() => _statusMessage = '调整失败: ${result.stderr}');
      }
    } catch (e) {
      setState(() => _statusMessage = '调整失败: $e');
    }
  }

  void _saveCurrentLayout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('保存窗口布局'),
        content: TextField(
          controller: _layoutNameController,
          decoration: const InputDecoration(
            labelText: '布局名称',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () {
              final name = _layoutNameController.text.trim();
              if (name.isNotEmpty) {
                final layout = WindowLayout(
                  name: name,
                  windows: List.from(_windows),
                  savedAt: DateTime.now(),
                );
                setState(() {
                  _savedLayouts.add(layout);
                  _statusMessage = '已保存布局: $name';
                });
                _saveLayoutsToFile();
                _layoutNameController.clear();
                Navigator.pop(ctx);
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _restoreLayout(WindowLayout layout) async {
    setState(() {
      _isLoading = true;
      _statusMessage = '正在恢复布局: ${layout.name}';
    });

    for (var window in layout.windows) {
      await _moveWindow(window, window.x, window.y);
      await _resizeWindow(window, window.width, window.height);
    }

    setState(() {
      _isLoading = false;
      _statusMessage = '已恢复布局: ${layout.name}';
    });
    _refreshWindows();
  }

  void _deleteLayout(int index) {
    setState(() {
      _savedLayouts.removeAt(index);
      _statusMessage = '已删除布局';
    });
    _saveLayoutsToFile();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('窗口标签管理'),
        backgroundColor: const Color(0xFF9C27B0),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '刷新窗口',
            onPressed: _isLoading ? null : _refreshWindows,
          ),
          IconButton(
            icon: const Icon(Icons.save),
            tooltip: '保存当前布局',
            onPressed: _windows.isEmpty ? null : _saveCurrentLayout,
          ),
        ],
      ),
      body: Row(
        children: [
          // Left: Window list
          Expanded(
            flex: 3,
            child: Column(
              children: [
                if (_statusMessage.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(8),
                    color: Colors.purple[50],
                    width: double.infinity,
                    child: Row(
                      children: [
                        if (_isLoading) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        if (_isLoading) const SizedBox(width: 8),
                        Expanded(child: Text(_statusMessage, style: const TextStyle(fontSize: 13))),
                      ],
                    ),
                  ),
                Expanded(
                  child: _windows.isEmpty
                      ? Center(
                          child: Text(
                            _isLoading ? '正在加载...' : '未找到窗口',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _windows.length,
                          itemBuilder: (context, index) {
                            final w = _windows[index];
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: ExpansionTile(
                                leading: const Icon(Icons.window, color: Color(0xFF9C27B0)),
                                title: Text(w.appName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(w.title.isEmpty ? '(无标题)' : w.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text('位置: (${w.x}, ${w.y})'),
                                            ),
                                            Expanded(
                                              child: Text('大小: ${w.width} x ${w.height}'),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.end,
                                          children: [
                                            OutlinedButton(
                                              onPressed: () => _showMoveDialog(w),
                                              child: const Text('移动'),
                                            ),
                                            const SizedBox(width: 8),
                                            OutlinedButton(
                                              onPressed: () => _showResizeDialog(w),
                                              child: const Text('调整大小'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),

          // Right: Saved layouts
          Container(
            width: 250,
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: Colors.grey[300]!)),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  color: Colors.purple[50],
                  width: double.infinity,
                  child: const Text('已保存的布局', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  child: _savedLayouts.isEmpty
                      ? Center(
                          child: Text('暂无保存的布局', style: TextStyle(color: Colors.grey[600])),
                        )
                      : ListView.builder(
                          itemCount: _savedLayouts.length,
                          itemBuilder: (context, index) {
                            final layout = _savedLayouts[index];
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              child: ListTile(
                                title: Text(layout.name),
                                subtitle: Text(
                                  '${layout.windows.length}个窗口\n${layout.savedAt.toString().substring(0, 19)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                isThreeLine: true,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.restore, size: 20),
                                      tooltip: '恢复',
                                      onPressed: () => _restoreLayout(layout),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                                      tooltip: '删除',
                                      onPressed: () => _deleteLayout(index),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showMoveDialog(WindowInfo window) {
    final xController = TextEditingController(text: window.x.toString());
    final yController = TextEditingController(text: window.y.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('移动窗口: ${window.title}'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: xController,
                decoration: const InputDecoration(labelText: 'X', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: yController,
                decoration: const InputDecoration(labelText: 'Y', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () {
              final x = int.tryParse(xController.text) ?? window.x;
              final y = int.tryParse(yController.text) ?? window.y;
              _moveWindow(window, x, y);
              Navigator.pop(ctx);
            },
            child: const Text('移动'),
          ),
        ],
      ),
    );
  }

  void _showResizeDialog(WindowInfo window) {
    final wController = TextEditingController(text: window.width.toString());
    final hController = TextEditingController(text: window.height.toString());

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('调整大小: ${window.title}'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: wController,
                decoration: const InputDecoration(labelText: '宽度', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: hController,
                decoration: const InputDecoration(labelText: '高度', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () {
              final w = int.tryParse(wController.text) ?? window.width;
              final h = int.tryParse(hController.text) ?? window.height;
              _resizeWindow(window, w, h);
              Navigator.pop(ctx);
            },
            child: const Text('调整'),
          ),
        ],
      ),
    );
  }
}
