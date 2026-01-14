import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ja_JP');
  runApp(const ScheduleApp());
}

// ----------------------------------------------------------------------
// Models
// ----------------------------------------------------------------------

class Project {
  final String id;
  final String name;

  const Project({required this.id, required this.name});
}

class ScheduleItem {
  final String id;
  final String content;
  final String? groupId; // 同じ予定のグループID

  ScheduleItem({
    required this.id, 
    required this.content,
    this.groupId,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'content': content,
    if (groupId != null) 'groupId': groupId,
  };

  factory ScheduleItem.fromJson(Map<String, dynamic> json) {
    return ScheduleItem(
      id: json['id'],
      content: json['content'],
      groupId: json['groupId'],
    );
  }
}

// 日付とプロジェクトごとのスケジュール管理
class ScheduleData {
  // key: "yyyy-MM-dd", value: { "projectId": [items...] }
  Map<String, Map<String, List<ScheduleItem>>> _data = {};

  // データをロード
  void loadFromJson(String jsonStr) {
    try {
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      _data = {};
      decoded.forEach((dateKey, projectMap) {
        final pMap = projectMap as Map<String, dynamic>;
        final Map<String, List<ScheduleItem>> newPMap = {};
        pMap.forEach((projId, itemsList) {
          final list = (itemsList as List).map((e) => ScheduleItem.fromJson(e)).toList();
          newPMap[projId] = list;
        });
        _data[dateKey] = newPMap;
      });
    } catch (e) {
      debugPrint('Error loading data: $e');
      _data = {};
    }
  }

  String toJson() {
    return jsonEncode(_data);
  }

  List<ScheduleItem> getItems(DateTime date, String projectId) {
    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    return _data[dateKey]?[projectId] ?? [];
  }

  int getItemsCountForDay(DateTime date) {
    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    if (!_data.containsKey(dateKey)) return 0;
    
    int count = 0;
    _data[dateKey]!.forEach((_, items) {
       count += items.length;
    });
    return count;
  }
  
  // 指定日の全予定を取得（プロジェクトID込み）
  Map<String, List<ScheduleItem>> getAllItemsForDay(DateTime date) {
    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    return _data[dateKey] ?? {};
  }

  // 指定日以降で指定件数以上の予定がある日を取得
  List<DateTime> getBusyDates(DateTime from, int threshold) {
    final List<DateTime> busyDates = [];
    final fromDateStr = DateFormat('yyyy-MM-dd').format(from);
    
    _data.forEach((dateKey, projectMap) {
      if (dateKey.compareTo(fromDateStr) >= 0) {
        int count = 0;
        projectMap.forEach((_, items) {
          count += items.length;
        });
        if (count >= threshold) {
           try {
             busyDates.add(DateFormat('yyyy-MM-dd').parse(dateKey));
           } catch (e) {
             debugPrint('Error parsing date: $dateKey');
           }
        }
      }
    });
    
    busyDates.sort((a, b) => a.compareTo(b));
    return busyDates;
  }

  // グループIDを持つアイテムの中で、指定日が一番古いかどうかを判定
  bool isEarliestInGroup(String groupId, DateTime currentDate) {
    final currentKey = DateFormat('yyyy-MM-dd').format(currentDate);
    String earliestKey = currentKey;
    
    // 全データを走査して、同じgroupIdを持つアイテムを探す
    // 最適化の余地ありだが、データ量が少なければこれで十分
    // より効率的には別途groupIdのインデックスを持つべき
    for (var entry in _data.entries) {
       final dateKey = entry.key;
       // 現在の日付より未来の日付はチェック不要（現在がearliest候補なら）
       // しかし「現在より過去に同じgroupIdがあるか」を知りたいので、
       // dateKey < currentKey であるものを探せば良い。
       if (dateKey.compareTo(currentKey) < 0) {
          // 過去の日付をチェック
          bool found = false;
          for (var pMap in entry.value.values) {
             if (pMap.any((item) => item.groupId == groupId)) {
               found = true;
               break;
             }
          }
          if (found) {
            return false; // 過去に存在するので、現在アイテムはearliestではない
          }
       }
    }
    return true; // 過去に見つからなかった
  }

  bool additem(DateTime date, String projectId, String content, {String? groupId}) {
    final dateKey = DateFormat('yyyy-MM-dd').format(date);
    if (!_data.containsKey(dateKey)) {
      _data[dateKey] = {};
    }
    if (!_data[dateKey]!.containsKey(projectId)) {
      _data[dateKey]![projectId] = [];
    }

    final list = _data[dateKey]![projectId]!;
    if (list.length >= 3) {
      return false; // 3件制限
    }

    list.add(ScheduleItem(
      id: DateTime.now().millisecondsSinceEpoch.toString() + (groupId ?? ''), 
      content: content,
      groupId: groupId,
    ));
    return true;
  }

  void updateItem(DateTime date, String projectId, String itemId, String newContent) {
    final list = getItems(date, projectId);
    final index = list.indexWhere((e) => e.id == itemId);
    if (index != -1) {
      // groupId等は維持してcontentだけ更新
      final old = list[index];
      list[index] = ScheduleItem(id: itemId, content: newContent, groupId: old.groupId);
    }
  }

  void deleteItem(DateTime date, String projectId, String itemId) {
    final list = getItems(date, projectId);
    list.removeWhere((e) => e.id == itemId);
  }
}

// ----------------------------------------------------------------------
// Main App
// ----------------------------------------------------------------------

class ScheduleApp extends StatelessWidget {
  const ScheduleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Schedule Matrix',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
        useMaterial3: true,
      ),
      home: const MainScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  final ScheduleData _scheduleData = ScheduleData();
  bool _isLoading = true;
  
  // 案件リスト（可変）
  List<Project> _projects = [
    const Project(id: 'p1', name: '案件A'),
    const Project(id: 'p2', name: '案件B'),
    const Project(id: 'p3', name: '案件C'),
    const Project(id: 'p4', name: 'Other'),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    
    // プロジェクト順序のロード
    final jsonStr = prefs.getString('schedule_data');
    if (jsonStr != null) {
      setState(() {
        _scheduleData.loadFromJson(jsonStr);
      });
    }
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _saveData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('schedule_data', _scheduleData.toJson());
  }

  void _onReorderProjects(int oldIndex, int newIndex) {
    setState(() {
      if (oldIndex < newIndex) {
        newIndex -= 1;
      }
      final Project item = _projects.removeAt(oldIndex);
      _projects.insert(newIndex, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final pages = [
      ScheduleTablePage(
        scheduleData: _scheduleData, 
        projects: _projects,
        onSaveData: _saveData,
        onReorderProjects: _onReorderProjects,
      ),
      BusyDaysPage(
        scheduleData: _scheduleData,
        projects: _projects,
      ),
    ];

    return Scaffold(
      body: pages[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.calendar_view_month), label: 'スケジュール'),
          BottomNavigationBarItem(icon: Icon(Icons.warning), label: '混雑状況'),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Pages
// ----------------------------------------------------------------------

// ... (omitted ScheduleTablePage header)

class ScheduleTablePage extends StatefulWidget {
  final ScheduleData scheduleData;
  final List<Project> projects;
  final VoidCallback onSaveData;
  final Function(int, int) onReorderProjects;

  const ScheduleTablePage({
    super.key, 
    required this.scheduleData, 
    required this.projects,
    required this.onSaveData,
    required this.onReorderProjects,
  });

  @override
  State<ScheduleTablePage> createState() => _ScheduleTablePageState();
}

class _ScheduleTablePageState extends State<ScheduleTablePage> {
  // ... (omitted controllers)
  final ScrollController _horizontalController = ScrollController();
  final ScrollController _verticalController = ScrollController();
  final ScrollController _headerScrollController = ScrollController();
  late DateTime _startDate;

  @override
  void initState() {
    super.initState();
    _startDate = DateTime.now().subtract(const Duration(days: 5)); 
    _horizontalController.addListener(() {
      if (_headerScrollController.hasClients) {
        _headerScrollController.jumpTo(_horizontalController.offset);
      }
    });
  }
  
  @override
  void dispose() {
    _horizontalController.dispose();
    _verticalController.dispose();
    _headerScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('案件スケジュール'),
        actions: [
          IconButton(
            icon: const Icon(Icons.today),
            onPressed: () { },
          )
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          showDialog(
            context: context,
            builder: (ctx) => MultiDateScheduleDialog(
               projects: widget.projects,
               onSave: (dates, projectId, content) {
                  final groupId = DateTime.now().millisecondsSinceEpoch.toString();
                  int successCount = 0;
                  for (final date in dates) {
                     if (widget.scheduleData.additem(date, projectId, content, groupId: groupId)) {
                       successCount++;
                     }
                  }
                  widget.onSaveData();
                  setState(() {});
                  Navigator.pop(ctx);
                  
                  if (successCount < dates.length) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${dates.length - successCount}件の日付で登録に失敗しました（上限）')),
                    );
                  }
               },
            ),
          );
        },
        child: const Icon(Icons.add),
      ),
      body: Column(
      // ... (omitted body content to keep it shorter, will be preserved by replacement tool if context matches)
        children: [
          // ヘッダー部分
          Row(
            children: [
              const SizedBox(
                width: 80,
                height: 50,
                child: Center(child: Text('日付', style: TextStyle(fontWeight: FontWeight.bold))),
              ),
              Expanded(
                child: SizedBox(
                   height: 50,
                   child: ReorderableListView.builder(
                     scrollDirection: Axis.horizontal,
                     scrollController: _headerScrollController, 
                     onReorder: widget.onReorderProjects,
                     buildDefaultDragHandles: false,
                     itemCount: widget.projects.length,
                     itemBuilder: (context, index) {
                        final p = widget.projects[index];
                        return Container(
                           key: ValueKey(p.id),
                           width: 120,
                           decoration: BoxDecoration(
                             border: Border(
                               left: BorderSide(color: Colors.grey.shade300),
                               bottom: BorderSide(color: Colors.grey.shade300),
                             ),
                             color: Colors.grey.shade100,
                           ),
                           child: Row(
                             children: [
                               Expanded(
                                 child: Text(
                                   p.name,
                                   style: const TextStyle(fontWeight: FontWeight.bold),
                                   textAlign: TextAlign.center,
                                 ),
                               ),
                               ReorderableDragStartListener(
                                 index: index,
                                 child: const Padding(
                                   padding: EdgeInsets.only(right: 8.0, left: 4.0),
                                   child: Icon(Icons.drag_handle, color: Colors.grey),
                                 ),
                               ),
                             ],
                           ),
                        );
                     },
                   ),
                ),
              ),
            ],
          ),
          
          Expanded(
            child: SingleChildScrollView(
              controller: _verticalController,
              scrollDirection: Axis.vertical,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 80,
                    child: Column(
                      children: List.generate(100, (index) {
                        final date = _startDate.add(Duration(days: index));
                        return Container(
                          height: 120, 
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: Colors.grey.shade300),
                              right: BorderSide(color: Colors.grey.shade300),
                            ),
                            color: Colors.white,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(DateFormat('M/d').format(date)),
                              Text(DateFormat('(E)', 'ja_JP').format(date),
                                  style: TextStyle(
                                      color: date.weekday == 6 ? Colors.blue :
                                             date.weekday == 7 ? Colors.red : Colors.grey
                                  )
                              ),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      controller: _horizontalController,
                      child: Column(
                        children: List.generate(100, (index) {
                          final date = _startDate.add(Duration(days: index));
                          return Row(
                            children: widget.projects.map((project) {
                              return _buildCell(context, date, project);
                            }).toList(),
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCell(BuildContext context, DateTime date, Project project) {
    final items = widget.scheduleData.getItems(date, project.id);
    final int emptySlots = 3 - items.length;
    
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        border: Border(
          right: BorderSide(color: Colors.grey.shade300),
          bottom: BorderSide(color: Colors.grey.shade300),
        ),
      ),
      child: InkWell(
        onTap: () async {
          await showDialog(
            context: context,
            builder: (ctx) => ScheduleDialog(
              date: date,
              project: project,
              items: items,
              onSave: (content) {
                 final success = widget.scheduleData.additem(date, project.id, content);
                 if (success) {
                   widget.onSaveData();
                   setState(() {});
                 } else {
                   ScaffoldMessenger.of(context).showSnackBar(
                     const SnackBar(content: Text('登録できるのは3件までです')),
                   );
                 }
                 Navigator.pop(ctx);
              },
              onUpdate: (id, content) {
                widget.scheduleData.updateItem(date, project.id, id, content);
                widget.onSaveData();
                setState(() {});
                Navigator.pop(ctx);
              },
              onDelete: (id) {
                widget.scheduleData.deleteItem(date, project.id, id);
                widget.onSaveData();
                setState(() {});
                Navigator.pop(ctx);
              },
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...items.map((item) {
              // 色の決定ロジック
              // groupIdがなければ青
              // groupIdがあれば、isEarliestなら青、そうでなければグレー
              final isBlue = item.groupId == null || 
                             widget.scheduleData.isEarliestInGroup(item.groupId!, date);
                             
              return Expanded(
                flex: 1,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(1),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: isBlue ? Colors.blue.shade50 : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: isBlue ? Colors.blue.shade100 : Colors.grey.shade300),
                  ),
                  child: Text(
                    item.content,
                    style: TextStyle(
                      fontSize: 10, 
                      color: isBlue ? Colors.black : Colors.grey.shade700
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              );
            }),
            // 空きスペースに+アイコンを中央表示
             if (emptySlots > 0)
               Expanded(
                 flex: emptySlots, 
                 child: const Center(
                   child: Icon(Icons.add, color: Colors.black12),
                 ),
               )
          ],
        ),
      ),
    );
  }
}

class MultiDateScheduleDialog extends StatefulWidget {
  final List<Project> projects;
  final Function(List<DateTime>, String, String) onSave;

  const MultiDateScheduleDialog({
    super.key,
    required this.projects,
    required this.onSave,
  });

  @override
  State<MultiDateScheduleDialog> createState() => _MultiDateScheduleDialogState();
}

class _MultiDateScheduleDialogState extends State<MultiDateScheduleDialog> {
  final TextEditingController _contentController = TextEditingController();
  String? _selectedProjectId;
  List<DateTime> _selectedDates = [];

  @override
  void initState() {
    super.initState();
    if (widget.projects.isNotEmpty) {
      _selectedProjectId = widget.projects.first.id;
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
         // 時間正規化
         final d = DateTime(picked.year, picked.month, picked.day);
         if (!_selectedDates.any((existing) => existing.year == d.year && existing.month == d.month && existing.day == d.day)) {
           _selectedDates.add(d);
           _selectedDates.sort(); // 日付順にソートしておくと「最初」がわかりやすい（ロジック上は関係ないが）
         }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('一括予定追加'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              value: _selectedProjectId,
              items: widget.projects.map((p) => DropdownMenuItem(
                value: p.id,
                child: Text(p.name),
              )).toList(),
              onChanged: (val) {
                setState(() {
                  _selectedProjectId = val;
                });
              },
              decoration: const InputDecoration(labelText: '案件'),
            ),
            TextField(
              controller: _contentController,
              decoration: const InputDecoration(labelText: '予定内容'),
            ),
            const SizedBox(height: 16),
            const Text('日付 (追加順に青→グレーとなります):', style: TextStyle(fontSize: 12)),
            Wrap(
              spacing: 4,
              children: _selectedDates.map((d) => Chip(
                label: Text(DateFormat('M/d').format(d)),
                onDeleted: () {
                  setState(() {
                    _selectedDates.remove(d);
                  });
                },
              )).toList(),
            ),
            TextButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_month),
              label: const Text('日付を追加'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: () {
            final content = _contentController.text.trim();
            if (content.isEmpty || _selectedProjectId == null || _selectedDates.isEmpty) {
              return;
            }
            widget.onSave(_selectedDates, _selectedProjectId!, content);
          },
          child: const Text('追加'),
        ),
      ],
    );
  }
}





class BusyDaysPage extends StatelessWidget {
  final ScheduleData scheduleData;
  final List<Project> projects;

  const BusyDaysPage({
    super.key, 
    required this.scheduleData,
    required this.projects,
  });

  @override
  Widget build(BuildContext context) {
    // 今日以降で3件以上の予定がある日を抽出
    final today = DateTime.now();
    // 時間情報をクリアして比較用にする
    final normalize = (DateTime d) => DateTime(d.year, d.month, d.day);
    final start = normalize(today);
    
    final List<DateTime> busyDays = scheduleData.getBusyDates(start, 3);

    return Scaffold(
      appBar: AppBar(
        title: const Text('混雑状況 (今日以降)'),
      ),
      body: busyDays.isEmpty
        ? const Center(child: Text('混雑している日はありません'))
        : ListView.builder(
            itemCount: busyDays.length,
            itemBuilder: (context, index) {
              final date = busyDays[index];
              final allItems = scheduleData.getAllItemsForDay(date);
              final count = scheduleData.getItemsCountForDay(date);
              
              return Card(
                margin: const EdgeInsets.all(8),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                       Text(
                         '${DateFormat('yyyy/MM/dd (E)', 'ja_JP').format(date)} - 合計 ${count}件',
                         style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                       ),
                       const Divider(),
                       ...projects.where((p) => allItems.containsKey(p.id) && allItems[p.id]!.isNotEmpty).map((p) {
                         final pItems = allItems[p.id]!;
                         return Padding(
                           padding: const EdgeInsets.symmetric(vertical: 4),
                           child: Column(
                             crossAxisAlignment: CrossAxisAlignment.start,
                             children: [
                               Text(p.name, style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.bold)),
                               ...pItems.map((item) => Text('・ ${item.content}')),
                             ],
                           ),
                         );
                       }),
                    ],
                  ),
                ),
              );
            },
          ),
    );
  }
}


class ScheduleDialog extends StatefulWidget {
  final DateTime date;
  final Project project;
  final List<ScheduleItem> items;
  final Function(String) onSave;
  final Function(String, String) onUpdate;
  final Function(String) onDelete;

  const ScheduleDialog({
    super.key,
    required this.date,
    required this.project,
    required this.items,
    required this.onSave,
    required this.onUpdate,
    required this.onDelete,
  });

  @override
  State<ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<ScheduleDialog> {
  final TextEditingController _textController = TextEditingController();
  ScheduleItem? _editingItem; 

  @override
  Widget build(BuildContext context) {
    final isEditing = _editingItem != null;

    return AlertDialog(
      title: Text('${DateFormat('MM/dd').format(widget.date)} - ${widget.project.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isEditing && widget.items.isNotEmpty) ...[
              const Text('登録済み予定:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...widget.items.map((item) => ListTile(
                title: Text(item.content),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, size: 20),
                      onPressed: () {
                        setState(() {
                          _editingItem = item;
                          _textController.text = item.content;
                        });
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                      onPressed: () {
                        widget.onDelete(item.id);
                      },
                    ),
                  ],
                ),
              )),
              if (widget.items.length < 3) ...[
                const Divider(),
                const Text('新規追加'),
              ]
            ],
            
            if (isEditing || widget.items.length < 3)
              TextField(
                controller: _textController,
                decoration: InputDecoration(
                  labelText: isEditing ? '内容を編集' : '予定内容',
                  hintText: '例: MTG, 資料作成...',
                ),
                autofocus: true,
              ),
              
            if (!isEditing && widget.items.length >= 3)
              const Padding(
                padding: EdgeInsets.only(top: 16.0),
                child: Text('これ以上登録できません（最大3件）', style: TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (isEditing) {
              setState(() {
                _editingItem = null;
                _textController.clear();
              });
            } else {
              Navigator.pop(context);
            }
          },
          child: Text(isEditing ? 'キャンセル' : '閉じる'),
        ),
        if (isEditing || widget.items.length < 3)
          FilledButton(
            onPressed: () {
              final text = _textController.text.trim();
              if (text.isEmpty) return;

              if (isEditing) {
                widget.onUpdate(_editingItem!.id, text);
              } else {
                widget.onSave(text);
              }
            },
            child: Text(isEditing ? '更新' : '追加'),
          ),
      ],
    );
  }
}
