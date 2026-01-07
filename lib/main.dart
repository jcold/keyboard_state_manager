import 'package:flutter/material.dart';
import 'keyboard_state_manager.dart';

// ==================== 使用示例 ====================

/// 示例：笔记编辑器
class NoteEditorExample extends StatefulWidget {
  @override
  State<NoteEditorExample> createState() => _NoteEditorExampleState();
}

class _NoteEditorExampleState extends State<NoteEditorExample> {
  double? _lockedToolbarHeight;
  bool _showSecondaryToolbar = false;
  double _lastTotalHeight = 56.0; // 保存上次的总高度（一级工具栏高度），用于动画

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: Text('键盘状态管理示例')),
      body: KeyboardStateManager(
        // 键盘开始显示/隐藏
        onStateStart: (event) {
          debugPrint('🚀 键盘状态开始: ${event.state}');

          if (event.state == KeyboardState.showing) {
            // 键盘开始显示
            debugPrint('   键盘即将显示');
          } else if (event.state == KeyboardState.hiding) {
            // 键盘开始隐藏
            debugPrint('   键盘即将隐藏');
          }
        },

        // 键盘状态变化中（动画每帧）
        onStateChange: (event) {
          debugPrint('📊 键盘高度变化: ${event.currentHeight.toStringAsFixed(1)}px');
        },

        // 键盘状态稳定
        onStateEnd: (event) {
          debugPrint('✅ 键盘状态稳定: ${event.state}, 最终高度: ${event.finalHeight}');

          if (event.state == KeyboardState.shown) {
            // 键盘完全显示，获取最终高度
            debugPrint('   键盘最终高度: ${event.finalHeight}px');
          } else if (event.state == KeyboardState.hidden) {
            // 键盘完全隐藏，解锁工具栏高度
            if (!_showSecondaryToolbar) {
              setState(() => _lockedToolbarHeight = null);
              debugPrint('   解锁工具栏高度');
            }
          }
        },

        builder: (context, keyboardEvent) {
          // 计算工具栏高度
          final secondaryHeight = _showSecondaryToolbar
              ? (_lockedToolbarHeight ??
                    keyboardEvent.finalHeight ??
                    keyboardEvent.currentHeight)
              : 0.0;

          final primaryHeight = 56.0;
          final totalToolbarHeight = primaryHeight + secondaryHeight;
          
          // 更新保存的总高度（用于动画）
          if (totalToolbarHeight > 0) {
            _lastTotalHeight = totalToolbarHeight;
          }
          
          final shouldShowToolbar =
              keyboardEvent.isVisible || _showSecondaryToolbar;

          // 计算工具栏组的位置
          // 如果键盘可见，工具栏在键盘上方
          // 如果显示二级工具栏，工具栏在底部
          // 否则，工具栏向下滑出屏幕
          final toolbarBottom = keyboardEvent.isVisible
              ? keyboardEvent.currentHeight
              : (_showSecondaryToolbar ? 0.0 : -_lastTotalHeight);

          // 计算内容区底部 padding
          // 当工具栏在屏幕内时（bottom >= 0），需要添加 padding
          // 当工具栏滑出屏幕时（bottom < 0），不需要 padding
          final effectiveToolbarHeight = toolbarBottom >= 0 ? totalToolbarHeight : 0.0;
          final bottomPadding = keyboardEvent.isVisible
              ? (keyboardEvent.currentHeight + effectiveToolbarHeight)
              : effectiveToolbarHeight;

          return Stack(
            children: [
              // 内容区
              Positioned.fill(
                child: AnimatedPadding(
                  duration: Duration(milliseconds: 2000),
                  curve: Curves.easeInOut,
                  padding: EdgeInsets.only(bottom: bottomPadding),
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _buildStatusCard(keyboardEvent),
                          SizedBox(height: 16),
                          TextField(
                            decoration: InputDecoration(
                              labelText: '测试输入框',
                              border: OutlineInputBorder(),
                            ),
                            maxLines: 5,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // 合并的工具栏组（上下滑动）
              AnimatedPositioned(
                duration: Duration(milliseconds: 2000),
                curve: Curves.easeInOut,
                bottom: toolbarBottom,
                left: 0,
                right: 0,
                height: shouldShowToolbar ? totalToolbarHeight : _lastTotalHeight,
                child: IgnorePointer(
                  ignoring: !shouldShowToolbar,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 一级工具栏
                      Container(
                        height: primaryHeight,
                        color: Colors.blue[700],
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              icon: Icon(Icons.more_vert, color: Colors.white),
                              onPressed: () =>
                                  _toggleSecondaryToolbar(keyboardEvent),
                            ),
                            Text('一级工具栏',
                                style: TextStyle(color: Colors.white)),
                          ],
                        ),
                      ),
                      // 二级工具栏（始终存在，通过高度动画控制显示/隐藏）
                      AnimatedContainer(
                        duration: Duration(milliseconds: 2000),
                        curve: Curves.easeInOut,
                        height: secondaryHeight,
                        color: Colors.grey[200],
                        child: secondaryHeight > 0
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text('二级工具栏'),
                                    Text(
                                      '高度: ${secondaryHeight.toStringAsFixed(0)}px',
                                    ),
                                    Text(
                                      '锁定: ${_lockedToolbarHeight != null ? "是" : "否"}',
                                    ),
                                  ],
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatusCard(KeyboardStateEvent event) {
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '键盘状态监控',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Divider(),
            _buildStatusRow(
              '状态',
              _getStateText(event.state),
              _getStateColor(event.state),
            ),
            _buildStatusRow(
              '可见',
              event.isVisible ? '是' : '否',
              event.isVisible ? Colors.green : Colors.red,
            ),
            _buildStatusRow(
              '动画中',
              event.isAnimating ? '是' : '否',
              event.isAnimating ? Colors.orange : Colors.grey,
            ),
            _buildStatusRow(
              '当前高度',
              '${event.currentHeight.toStringAsFixed(1)}px',
              Colors.blue,
            ),
            _buildStatusRow(
              '最终高度',
              event.finalHeight != null
                  ? '${event.finalHeight!.toStringAsFixed(1)}px'
                  : '未知',
              Colors.purple,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusRow(String label, String value, Color color) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[700])),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              value,
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  String _getStateText(KeyboardState state) {
    switch (state) {
      case KeyboardState.hidden:
        return '隐藏';
      case KeyboardState.showing:
        return '显示中';
      case KeyboardState.shown:
        return '已显示';
      case KeyboardState.hiding:
        return '隐藏中';
    }
  }

  Color _getStateColor(KeyboardState state) {
    switch (state) {
      case KeyboardState.hidden:
        return Colors.grey;
      case KeyboardState.showing:
        return Colors.orange;
      case KeyboardState.shown:
        return Colors.green;
      case KeyboardState.hiding:
        return Colors.orange;
    }
  }

  void _toggleSecondaryToolbar(KeyboardStateEvent event) {
    setState(() {
      _showSecondaryToolbar = !_showSecondaryToolbar;

      if (_showSecondaryToolbar) {
        // 打开工具栏：锁定当前键盘高度
        _lockedToolbarHeight = event.finalHeight ?? event.currentHeight;
        debugPrint('🔒 锁定工具栏高度: $_lockedToolbarHeight');

        // 隐藏键盘
        FocusScope.of(context).unfocus();
      } else {
        // 关闭工具栏：显示键盘
        debugPrint('🔓 关闭工具栏');
      }
    });
  }
}

void main() {
  runApp(
    MaterialApp(home: NoteEditorExample(), debugShowCheckedModeBanner: false),
  );
}
