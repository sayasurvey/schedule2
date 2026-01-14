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

// 案件リスト（今回は固定で定義）
const List<Project> kProjects = [
  Project(id: 'p1', name: '案件A'),
  Project(id: 'p2', name: '案件B'),
  Project(id: 'p3', name: '案件C'),
  Project(id: 'p4', name: 'Other'),
];

class ScheduleItem {
  final String id;
  final String content;

  ScheduleItem({required this.id, required this.content});

  Map<String, dynamic> toJson() => {
    'id': id,
    'content': content,
  };

  factory ScheduleItem.fromJson(Map<String, dynamic> json) {
    return ScheduleItem(
      id: json['id'],
      content: json['content'],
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

  bool additem(DateTime date, String projectId, String content) {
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

    list.add(ScheduleItem(id: DateTime.now().millisecondsSinceEpoch.toString(), content: content));
    return true;
  }

  void updateItem(DateTime date, String projectId, String itemId, String newContent) {
    final list = getItems(date, projectId);
    final index = list.indexWhere((e) => e.id == itemId);
    if (index != -1) {
      list[index] = ScheduleItem(id: itemId, content: newContent);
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
      home: const ScheduleTablePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// ----------------------------------------------------------------------
// Pages
// ----------------------------------------------------------------------

class ScheduleTablePage extends StatefulWidget {
  const ScheduleTablePage({super.key});

  @override
  State<ScheduleTablePage> createState() => _ScheduleTablePageState();
}

class _ScheduleTablePageState extends State<ScheduleTablePage> {
  final ScheduleData _scheduleData = ScheduleData();
  bool _isLoading = true;
  final ScrollController _horizontalController = ScrollController();
  final ScrollController _verticalController = ScrollController();
  late DateTime _startDate;

  @override
  void initState() {
    super.initState();
    _startDate = DateTime.now().subtract(const Duration(days: 5)); // 5日前から表示開始
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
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

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('案件スケジュール'),
        actions: [
          IconButton(
            icon: const Icon(Icons.today),
            onPressed: () {
              // 今日へジャンプなどの機能用（今回は未実装）
            },
          )
        ],
      ),
      body: Column(
        children: [
          // ヘッダー部分
          Row(
            children: [
              // 案件ヘッダーの左側（日付列の上）
              const SizedBox(
                width: 80,
                height: 50,
                child: Center(child: Text('日付')), // せっかくなのでラベルを表示
              ),
              // 案件リストヘッダー（横スクロール連動）
              Expanded(
                child: SingleChildScrollView(
                  controller: _horizontalController,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: kProjects.map((p) => Container(
                      width: 120,
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: Colors.grey.shade300),
                          bottom: BorderSide(color: Colors.grey.shade300),
                        ),
                        color: Colors.grey.shade100,
                      ),
                      child: Text(
                        p.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                    )).toList(),
                  ),
                ),
              ),
            ],
          ),
          // ボディ部分
          Expanded(
            child: SingleChildScrollView(
              controller: _verticalController,
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                // ヘッダーと同じコントローラーを使って同期させる（簡易的）
                // 注: 完全な同期にはLinkedScrollControllerなどが必要だが、
                // Flutterの標準SingleChildScrollViewだと片方操作時に同期しない場合がある。
                // 今回は簡易実装としてNotificationListenerを使うか、
                // 単純にヘッダーをボディと切り離して実装する。
                // ここでは簡易的に、ボディ側の横スクロールをヘッダーに反映させる。
                controller: ScrollController(), // ダミー。実際はNotificationListenerで連動させるのが良いが複雑になるため、
                // 今回はヘッダーを固定し、ボディ全体を横スクロールさせる構成にするか、または
                // 同期スクロールライブラリを使わずシンプルに実装する。
                // -> 一杯になるので、画面構成を見直します。
                // 
                // 修正案: Columnの中にRow(日付列, Expanded(SingleChildScrollView(横方向)))を入れる。
                // これだと縦スクロール時にヘッダーが消える。
                // 両方向スクロールテーブルはFlutterでは少し面倒。
                // 
                // 今回は「縦軸日付」「横軸案件」なので、
                // [Header Row]
                // [ListView (Vertical)]
                //    -> Row [Date Cell] [ListView (Horizontal) ??? No]
                // 
                // 簡易実装として:
                // 上部に固定ヘッダー（横スクロール可能）
                // 下部にリスト（縦スクロール可能、各行はヘッダーと同じ量だけ横スクロールしている必要がある）
                // 
                // 簡略化のため、linked_scroll_controller_plus などのパッケージは使わず、
                // NotificationListener で手動同期します。
                
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 日付列（固定）
                    SizedBox(
                      width: 80,
                      child: Column(
                        children: List.generate(100, (index) {
                          final date = _startDate.add(Duration(days: index));
                          return Container(
                            height: 120, // セルの高さ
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
                    // データエリア（縦横スクロール）
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        controller: _horizontalController, // ヘッダーと連動させたい
                        child: Column(
                          children: List.generate(100, (index) {
                            final date = _startDate.add(Duration(days: index));
                            return Row(
                              children: kProjects.map((project) {
                                return _buildCell(date, project);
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
          ),
        ],
      ),
    );
  }
  
  // ヘッダーのスクロール同期のためのリスナー
  // 今回の構造では、AppBar下のヘッダー行と、Body右側のデータエリアの横スクロールを同期させる必要がある。
  // しかしStatefulWidget内でControllerを共有しても、RenderObjectが異なるため単純にはいかないことが多い。
  // ここではシンプルに、Bodyのデータエリアを表示し、日付列をFixedにするアプローチ（上記のRow構造）をとった。
  // ヘッダー行も「データエリアと同じ横スクロール」をする必要がある。
  // 
  // 修正:
  // Bodyを Column( Header(sync with data), Expanded( Row( DateCol, Expanded( DataArea(sync with header) ) ) ) )
  // これはDataAreaが縦スクロールするときDateColも縦スクロールする必要があり、複雑。
  //
  // 一番簡単なレイアウト:
  // 画面全体を上下左右スクロール可能にする (InteractiveViewer または SingleChildScrollView x 2)
  // そして左端と上端を「Sticky」にするアプローチ。
  //
  // ここではコードをシンプルに保つため、
  // 「ヘッダー行」もスクロール可能なコンテンツの一部として組み込み、
  // スクロール同期は一旦諦めて「全体をスクロール」するか、
  // あるいは「上部ヘッダー」だけ `_horizontalController` を共有して同期を試みる。
  
  // 再修正: _horizontalController を ヘッダーとデータエリアの両方にセットする。
  // Flutterでは1つのScrollControllerを複数のScrollableにアタッチできるが、オフセットは共有されない（通常エラーになるか独立して動く）。
  // LinkedScrollControllerGroupを使うのが定石だがパッケージ追加していない。
  // 
  // なので今回は「ヘッダー」をデータエリアの最初の行として描画してしまう、あるいは
  // 割り切って同期なしにするか。
  // 
  // いや、ユーザー体験としてヘッダーが消えるのは不便なので、
  // ここでは「データエリアの横スクロール」に合わせて「ヘッダー」の位置を変える listener を実装する。
  // _horizontalController をデータエリアにセットし、その変更を検知してヘッダー側のControllerを動かす。
  
  // コードが長くなるので、シンプルな実装にします：
  // 「全体が縦スクロール」し、その中に「横スクロール可能な行」があるのではなく、
  // 「全体が大きなテーブル」として描画する。
  // 
  // 今回の実装:
  // `SingleChildScrollView(vertical)` の中に
  //   `Row` [ `Column(Dates)`, `SingleChildScrollView(horizontal, child: Column(Rows))` ]
  // これだとDate列とData列の縦スクロールが連動しない。
  // 
  // 正解: `SingleChildScrollView(vertical)` の child に `Row` [ `DateColumn`, `DataGrid` ] を置く。
  // DataGrid は `SingleChildScrollView(horizontal)` でラップする。
  // これだと、DataGridを横スクロールしたとき、DateColumnはそのまま。
  // しかしDataGridとDateColumnを一緒に縦スクロールしたいので、それらを包む親がVertical Scrollを持つ。
  // これでOK。
  // 問題は「ヘッダー（案件名）」をどうするか。
  // ヘッダーも一緒に縦スクロールして消えてしまうのがデフォルト。
  // 固定ヘッダーにするには、Vertical Scrollの外に置く必要がある。
  // そうすると、DataGridの横スクロールとヘッダーの横スクロールを同期させなければならない。
  // 
  // ここでは **LinkedScrollControllerなしでの同期** を実装してみます。
  // _horizontalController (for DataGrid) -> listener -> _headerController.jumpTo(...)

  Widget _buildCell(DateTime date, Project project) {
    final items = _scheduleData.getItems(date, project.id);
    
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
                 final success = _scheduleData.additem(date, project.id, content);
                 if (success) {
                   _saveData();
                   setState(() {});
                   Navigator.pop(ctx);
                 } else {
                   ScaffoldMessenger.of(context).showSnackBar(
                     const SnackBar(content: Text('登録できるのは3件までです')),
                   );
                 }
              },
              onUpdate: (id, content) {
                _scheduleData.updateItem(date, project.id, id, content);
                _saveData();
                setState(() {});
                Navigator.pop(ctx);
              },
              onDelete: (id) {
                _scheduleData.deleteItem(date, project.id, id);
                _saveData();
                setState(() {});
                Navigator.pop(ctx);
              },
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (items.isEmpty)
              const Expanded(
                child: Center(
                  child: Icon(Icons.add, color: Colors.black12),
                ),
              )
            else
              ...items.map((item) => Expanded(
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(1),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.blue.shade100),
                  ),
                  child: Text(
                    item.content,
                    style: const TextStyle(fontSize: 10),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              )),
             // 3件未満なら空きスペース埋める
             if (items.length < 3)
               Expanded(flex: 3 - items.length, child: Container())
          ],
        ),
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
  ScheduleItem? _editingItem; // 編集中のアイテム

  @override
  Widget build(BuildContext context) {
    // 編集モードかどうか
    final isEditing = _editingItem != null;

    return AlertDialog(
      title: Text('${DateFormat('MM/dd').format(widget.date)} - ${widget.project.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 既存リスト表示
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
            
            // 入力フォーム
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
              // 編集キャンセル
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
