/// 键盘状态管理模块
///
/// 提供完整的键盘状态监听和管理功能，包括：
/// - 键盘显示/隐藏状态检测
/// - 键盘高度变化监听
/// - 键盘状态变化回调（开始、变化中、结束）
/// - 防抖机制，避免频繁触发
/// - Provider 模式支持，方便在 widget 树中访问键盘状态
///
/// 主要类：
/// - [KeyboardState]: 键盘状态枚举（hidden, showing, shown, hiding）
/// - [KeyboardStateEvent]: 键盘状态变化事件，包含状态、当前高度、最终高度等信息
/// - [KeyboardStateManager]: 键盘状态管理器，提供状态监听和回调
/// - [KeyboardStateProvider]: InheritedWidget，提供 Provider 模式支持
/// - [KeyboardStateManagerWithProvider]: 带 Provider 的键盘状态管理器封装
///
/// 使用示例：
/// ```dart
/// KeyboardStateManager(
///   onStateStart: (event) {
///     print('键盘状态开始变化: ${event.state}');
///   },
///   onStateChange: (event) {
///     print('键盘高度变化: ${event.currentHeight}px');
///   },
///   onStateEnd: (event) {
///     print('键盘状态稳定: ${event.finalHeight}px');
///   },
///   builder: (context, event) {
///     return YourWidget(keyboardEvent: event);
///   },
/// )
/// ```
///
/// 依赖：
/// - flutter_keyboard_visibility: 用于检测键盘可见性

library keyboard_stateful.keyboard_state_manager;

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';

/// 键盘状态枚举
enum KeyboardState {
  hidden, // 完全隐藏
  showing, // 正在显示（动画中）
  shown, // 完全显示（动画结束）
  hiding, // 正在隐藏（动画中）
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

  bool get isVisible =>
      state == KeyboardState.showing || state == KeyboardState.shown;
  bool get isHidden => state == KeyboardState.hidden;
  bool get isAnimating =>
      state == KeyboardState.showing || state == KeyboardState.hiding;
  bool get isStable =>
      state == KeyboardState.shown || state == KeyboardState.hidden;

  @override
  String toString() =>
      'KeyboardStateEvent(state: $state, current: $currentHeight, final: $finalHeight)';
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
    super.key,
    this.onStateStart,
    this.onStateChange,
    this.onStateEnd,
    this.debounceDelay = const Duration(milliseconds: 100),
    this.rebuildOnHeightChange = true,
    required this.builder,
  });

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
    _keyboardSubscription = KeyboardVisibilityController().onChange.listen(
      _onKeyboardVisibilityChanged,
    );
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
    final height =
        View.of(context).viewInsets.bottom / View.of(context).devicePixelRatio;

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
      // 状态转换：从 showing→shown 或 hiding→hidden
      _stableHeight = _isKeyboardVisible ? _currentHeight : 0;
      _transitionToState(newState);
    } else if (_currentState == KeyboardState.shown && _isKeyboardVisible) {
      // 键盘已在显示状态，但高度发生了变化（如从全键盘切换到数字键盘）
      // 更新稳定高度和最终高度
      _stableHeight = _currentHeight;

      final event = KeyboardStateEvent(
        state: KeyboardState.shown,
        currentHeight: _currentHeight,
        finalHeight: _currentHeight,
      );

      // 通知高度已稳定（但状态未改变）
      widget.onStateEnd?.call(event);

      // 触发 rebuild 以更新 finalHeight
      setState(() {});
    }
  }

  /// 状态转换
  void _transitionToState(KeyboardState newState) {
    if (_currentState == newState) return;

    final oldState = _currentState;
    _currentState = newState;

    final isStable =
        newState == KeyboardState.shown || newState == KeyboardState.hidden;
    final event = KeyboardStateEvent(
      state: newState,
      currentHeight: _currentHeight,
      finalHeight: isStable ? (_isKeyboardVisible ? _currentHeight : 0) : null,
    );

    // 状态开始变化
    final oldIsStable =
        oldState == KeyboardState.shown || oldState == KeyboardState.hidden;
    final newIsAnimating =
        newState == KeyboardState.showing || newState == KeyboardState.hiding;
    if (oldIsStable && newIsAnimating) {
      widget.onStateStart?.call(event);
    }

    // 状态稳定
    if (isStable) {
      widget.onStateEnd?.call(event);
    }

    // 状态转换时总是触发 rebuild
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isStable =
        _currentState == KeyboardState.shown ||
        _currentState == KeyboardState.hidden;
    final event = KeyboardStateEvent(
      state: _currentState,
      currentHeight: _currentHeight,
      finalHeight: isStable ? _stableHeight : null,
    );

    return widget.builder(context, event);
  }
}

/// 便捷的 Provider 模式封装
class KeyboardStateProvider extends InheritedWidget {
  final KeyboardStateEvent event;

  const KeyboardStateProvider({
    super.key,
    required this.event,
    required super.child,
  });

  static KeyboardStateEvent? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<KeyboardStateProvider>()
        ?.event;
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
    super.key,
    this.onStateStart,
    this.onStateChange,
    this.onStateEnd,
    this.debounceDelay = const Duration(milliseconds: 300),
    this.rebuildOnHeightChange = false,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return KeyboardStateManager(
      onStateStart: onStateStart,
      onStateChange: onStateChange,
      onStateEnd: onStateEnd,
      debounceDelay: debounceDelay,
      rebuildOnHeightChange: rebuildOnHeightChange,
      builder: (context, event) {
        return KeyboardStateProvider(event: event, child: child);
      },
    );
  }
}
