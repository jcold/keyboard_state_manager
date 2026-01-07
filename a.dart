import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';

/// 键盘状态枚举
enum KeyboardState {
  hidden,      // 完全隐藏
  showing,     // 正在显示（动画中）
  shown,       // 完全显示（动画结束）
  hiding,      // 正在隐藏（动画中）
}

/// 键盘状态变化事件
class KeyboardStateEvent {
  final KeyboardState state;
  final double currentHeight;
  final double? finalHeight; // 只在 shown 状态时有值
  
  const KeyboardStateEvent({
    required this.state,
    required this.currentHeight,
    this.finalHeight,
  });
  
  bool get isVisible => state == KeyboardState.showing || state == KeyboardState.shown;
  bool get isHidden => state == KeyboardState.hidden;
  bool get isAnimating => state == KeyboardState.showing || state == KeyboardState.hiding;
  bool get isStable => state == KeyboardState.shown || state == KeyboardState.hidden;
  
  @override
  String toString() => 'KeyboardStateEvent(state: $state, current: $currentHeight, final: $finalHeight)';
}

/// 键盘状态管理器
class KeyboardStateManager extends StatefulWidget {
  /// 键盘状态开始变化时的回调
  final void Function(KeyboardStateEvent event)? onStateStart;
  
  /// 键盘状态变化过程中的回调（动画每帧）
  final void Function(KeyboardStateEvent event)? onStateChange;
  
  /// 键盘状态稳定后的回调（动画结束）
  final void Function(KeyboardStateEvent event)? onStateEnd;
  
  /// 防抖延迟（用于检测动画结束），默认 300ms
  final Duration debounceDelay;
  
  /// 是否在高度变化时重建 builder（默认 false，只在状态转换时重建）
  /// 设为 false 可以显著提升性能，避免键盘动画时每帧都重建
  final bool rebuildOnHeightChange;
  
  /// 子组件构建器
  final Widget Function(BuildContext context, KeyboardStateEvent event) builder;
  
  const KeyboardStateManager({
    Key? key,
    this.onStateStart,
    this.onStateChange,
    this.onStateEnd,
    this.debounceDelay = const Duration(milliseconds: 300),
    this.rebuildOnHeightChange = false,
    required this.builder,
  }) : super(key: key);

  @override
  State<KeyboardStateManager> createState() => _KeyboardStateManagerState();
}

class _KeyboardStateManagerState extends State<KeyboardStateManager> 
    with WidgetsBindingObserver {
  
  late StreamSubscription<bool> _keyboardSubscription;
  
  KeyboardState _currentState = KeyboardState.hidden;
  double _currentHeight = 0;
  double? _stableHeight; // 上次稳定时的高度
  
  Timer? _debounceTimer;
  bool _isKeyboardVisible = false;
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    // 监听键盘可见性变化
    _keyboardSubscription = KeyboardVisibilityController()
      .onChange
      .listen(_onKeyboardVisibilityChanged);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _keyboardSubscription.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 键盘可见性变化回调
  void _onKeyboardVisibilityChanged(bool visible) {
    _isKeyboardVisible = visible;
    
    if (visible) {
      // 键盘开始显示
      _transitionToState(KeyboardState.showing);
    } else {
      // 键盘开始隐藏
      _transitionToState(KeyboardState.hiding);
    }
  }

  /// 监听视图指标变化（获取键盘高度）
  @override
  void didChangeMetrics() {
    final height = View.of(context).viewInsets.bottom / 
        View.of(context).devicePixelRatio;
    
    if (height != _currentHeight) {
      _currentHeight = height;
      
      // 触发过程中的回调（不触发 rebuild）
      final event = KeyboardStateEvent(
        state: _currentState,
        currentHeight: _currentHeight,
        finalHeight: null,
      );
      widget.onStateChange?.call(event);
      
      // 只在配置允许时触发 rebuild
      if (widget.rebuildOnHeightChange) {
        setState(() {});
      }
      
      // 重置防抖计时器
      _debounceTimer?.cancel();
      _debounceTimer = Timer(widget.debounceDelay, _onHeightStable);
    }
  }

  /// 高度稳定后的回调
  void _onHeightStable() {
    if (!mounted) return;
    
    final newState = _isKeyboardVisible 
        ? KeyboardState.shown 
        : KeyboardState.hidden;
    
    if (_currentState != newState) {
      _stableHeight = _isKeyboardVisible ? _currentHeight : 0;
      _transitionToState(newState);
    }
  }

  /// 状态转换
  void _transitionToState(KeyboardState newState) {
    if (_currentState == newState) return;
    
    final oldState = _currentState;
    _currentState = newState;
    
    final event = KeyboardStateEvent(
      state: newState,
      currentHeight: _currentHeight,
      finalHeight: newState.isStable ? (_isKeyboardVisible ? _currentHeight : 0) : null,
    );
    
    // 状态开始变化
    if (oldState.isStable && newState.isAnimating) {
      widget.onStateStart?.call(event);
    }
    
    // 状态稳定
    if (newState.isStable) {
      widget.onStateEnd?.call(event);
    }
    
    // 状态转换时总是触发 rebuild
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final event = KeyboardStateEvent(
      state: _currentState,
      currentHeight: _currentHeight,
      finalHeight: _currentState.isStable ? _stableHeight : null,
    );
    
    return widget.builder(context, event);
  }
}

/// 便捷的 Provider 模式封装
class KeyboardStateProvider extends InheritedWidget {
  final KeyboardStateEvent event;
  
  const KeyboardStateProvider({
    Key? key,
    required this.event,
    required Widget child,
  }) : super(key: key, child: child);

  static KeyboardStateEvent? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<KeyboardStateProvider>()?.event;
  }

  static KeyboardStateEvent of(BuildContext context) {
    final event = maybeOf(context);
    assert(event != null, 'KeyboardStateProvider not found in context');
    return event!;
  }

  @override
  bool updateShouldNotify(KeyboardStateProvider oldWidget) {
    return event.state != oldWidget.event.state || 
           event.currentHeight != oldWidget.event.currentHeight ||
           event.finalHeight != oldWidget.event.finalHeight;
  }
}

/// 带 Provider 的键盘状态管理器
class KeyboardStateManagerWithProvider extends StatelessWidget {
  final void Function(KeyboardStateEvent event)? onStateStart;
  final void Function(KeyboardStateEvent event)? onStateChange;
  final void Function(KeyboardStateEvent event)? onStateEnd;
  final Duration debounceDelay;
  final bool rebuildOnHeightChange;
  final Widget child;
  
  const KeyboardStateManagerWithProvider({
    Key? key,
    this.onStateStart,
    this.onStateChange,
    this.onStateEnd,
    this.debounceDelay = const Duration(milliseconds: 300),
    this.rebuildOnHeightChange = false,
    required this.child,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return KeyboardStateManager(
      onStateStart: onStateStart,
      onStateChange: onStateChange,
      onStateEnd: onStateEnd,
      debounceDelay: debounceDelay,
      rebuildOnHeightChange: rebuildOnHeightChange,
      builder: (context, event) {
        return KeyboardStateProvider(
          event: event,
          child: child,
        );
      },
    );
  }
}

// ==================== 使用示例 ====================

/// 示例：笔记编辑器
class NoteEditorExample extends StatefulWidget {
  @override
  State<NoteEditorExample> createState() => _NoteEditorExampleState();
}

class _NoteEditorExampleState extends State<NoteEditorExample> {
  double? _lockedToolbarHeight;
  bool _showSecondaryToolbar = false;
  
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
              ? (_lockedToolbarHeight ?? keyboardEvent.finalHeight ?? keyboardEvent.currentHeight)
              : 0.0;
          
          final primaryHeight = 56.0;
          final shouldShowToolbar = keyboardEvent.isVisible || _showSecondaryToolbar;
          
          return Stack(
            children: [
              // 内容区
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: shouldShowToolbar 
                        ? (keyboardEvent.currentHeight + primaryHeight + secondaryHeight)
                        : 0,
                  ),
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
              
              // 二级工具栏
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: secondaryHeight,
                child: AnimatedContainer(
                  duration: Duration(milliseconds: 200),
                  color: Colors.grey[200],
                  child: _showSecondaryToolbar
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('二级工具栏'),
                              Text('高度: ${secondaryHeight.toStringAsFixed(0)}px'),
                              Text('锁定: ${_lockedToolbarHeight != null ? "是" : "否"}'),
                            ],
                          ),
                        )
                      : null,
                ),
              ),
              
              // 一级工具栏
              Positioned(
                bottom: _showSecondaryToolbar ? secondaryHeight : keyboardEvent.currentHeight,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !shouldShowToolbar,
                  child: AnimatedOpacity(
                    opacity: shouldShowToolbar ? 1.0 : 0.0,
                    duration: Duration(milliseconds: 200),
                    child: Container(
                      height: primaryHeight,
                      color: Colors.blue[700],
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            icon: Icon(Icons.command, color: Colors.white),
                            onPressed: () => _toggleSecondaryToolbar(keyboardEvent),
                          ),
                          Text(
                            '一级工具栏',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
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
            _buildStatusRow('状态', _getStateText(event.state), _getStateColor(event.state)),
            _buildStatusRow('可见', event.isVisible ? '是' : '否', event.isVisible ? Colors.green : Colors.red),
            _buildStatusRow('动画中', event.isAnimating ? '是' : '否', event.isAnimating ? Colors.orange : Colors.grey),
            _buildStatusRow('当前高度', '${event.currentHeight.toStringAsFixed(1)}px', Colors.blue),
            _buildStatusRow('最终高度', event.finalHeight != null ? '${event.finalHeight!.toStringAsFixed(1)}px' : '未知', Colors.purple),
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
      case KeyboardState.hidden: return '隐藏';
      case KeyboardState.showing: return '显示中';
      case KeyboardState.shown: return '已显示';
      case KeyboardState.hiding: return '隐藏中';
    }
  }
  
  Color _getStateColor(KeyboardState state) {
    switch (state) {
      case KeyboardState.hidden: return Colors.grey;
      case KeyboardState.showing: return Colors.orange;
      case KeyboardState.shown: return Colors.green;
      case KeyboardState.hiding: return Colors.orange;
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
  runApp(MaterialApp(
    home: NoteEditorExample(),
    debugShowCheckedModeBanner: false,
  ));
}