import 'dart:async';
import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/customer_transaction_service.dart';
import '../../shared/localization/app_language.dart';
import 'agent_capture.dart';
import 'agent_protocol.dart';
import 'agent_surface.dart';

typedef AgentRecord =
    Future<void> Function(String eventId, String kind, String content);

typedef AgentPredict =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> request);

class AgentOverlayController extends ChangeNotifier
    with WidgetsBindingObserver {
  static const pointerId = 2147483000;
  final AgentCapture capture;
  final AgentPredict predict;
  final String? Function() identity;
  final cursor = ValueNotifier<Offset?>(null);
  AgentState state = AgentState.idle;
  String status = '', result = '';
  int step = 0, _epoch = 0;
  bool _disposed = false;
  bool panelInteracting = false, historyError = false, _savingHistory = false;
  String question = '';
  Completer<String?>? _answer;
  AgentRecord? _recorder;
  String? _runUser, _recorderUser;
  DateTime? _deadline;
  final _pendingHistory =
      <
        ({
          String id,
          String kind,
          String content,
          String user,
          AgentRecord write,
        })
      >[];
  void setRecorder(AgentRecord recorder) {
    _recorder = recorder;
    _recorderUser = identity();
  }

  void _record(String kind, String content) {
    final user = identity(), write = _recorder;
    if (write == null ||
        user == null ||
        user != _runUser ||
        content.trim().isEmpty) {
      return;
    }
    _pendingHistory.add((
      id: CustomerTransactionService.newRequestId(),
      kind: kind,
      content: content,
      user: user,
      write: write,
    ));
    unawaited(retryHistory());
  }

  Future<void> retryHistory() async {
    if (_savingHistory || _disposed) return;
    _savingHistory = true;
    historyError = false;
    try {
      while (_pendingHistory.isNotEmpty && !_disposed) {
        final event = _pendingHistory.first;
        if (identity() != event.user) {
          _pendingHistory.removeAt(0);
          continue;
        }
        try {
          await event
              .write(event.id, event.kind, event.content)
              .timeout(const Duration(seconds: 12));
          _pendingHistory.removeAt(0);
        } catch (_) {
          historyError = true;
          break;
        }
      }
    } finally {
      _savingHistory = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool get waiting => state == AgentState.waiting;
  bool answer(String value) {
    final text = value.trim();
    if (!waiting ||
        _answer == null ||
        _answer!.isCompleted ||
        text.isEmpty ||
        text.length > 500) {
      return false;
    }
    _answer!.complete(text);
    return true;
  }

  Future<void> _waitForPanel(int epoch, String user) async {
    while (panelInteracting && _valid(epoch, user)) {
      if (_deadline != null && !DateTime.now().isBefore(_deadline!)) {
        stop(
          'Step or time limit reached. Review the screen before continuing.',
        );
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Rect? stopBounds;
  Rect? viewport;
  Future<void> Function(Offset)? moveCursor;
  Future<void> Function()? tapRipple;
  AgentOverlayController({
    required this.capture,
    AgentPredict? predict,
    String? Function()? identity,
  }) : predict = predict ?? _predict,
       identity =
           identity ?? (() => Supabase.instance.client.auth.currentUser?.id) {
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }
  static Future<Map<String, dynamic>> _predict(
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await Supabase.instance.client.functions
          .invoke('customer-visual-agent', body: body)
          .timeout(const Duration(seconds: 60));
      return Map<String, dynamic>.from(response.data as Map);
    } on FunctionException catch (e) {
      throw FormatException(
        e.details is Map
            ? e.details['error'].toString()
            : 'AI Agent is unavailable. Please try again.',
      );
    }
  }

  bool get active => state != AgentState.idle;
  void _onPointer(PointerEvent event) {
    if (active &&
        event is PointerDownEvent &&
        event.pointer != pointerId &&
        stopBounds?.contains(event.position) != true) {
      stop('You took control.');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (active && state != AppLifecycleState.resumed) {
      stop('AI Agent stopped when the app left the foreground.');
    }
  }

  void stop([String reason = 'AI Agent stopped.']) {
    if (active) _record('result', reason);
    if (_answer?.isCompleted == false) _answer!.complete(null);
    _answer = null;
    question = '';
    _epoch++;
    state = AgentState.idle;
    result = reason;
    cursor.value = null;
    if (!_disposed) notifyListeners();
  }

  void dismiss() {
    result = '';
    notifyListeners();
  }

  bool _valid(int epoch, String user) =>
      !_disposed && epoch == _epoch && active && identity() == user;
  void _phase(AgentState value, String label) {
    state = value;
    status = label;
    notifyListeners();
  }

  Iterable<({AgentTargetState target, Rect bounds})> _targets(
    AgentFrame frame,
  ) sync* {
    for (final target in AgentTarget.targets) {
      final bounds = target.bounds?.intersect(frame.viewport);
      if (bounds == null || bounds.isEmpty) continue;
      final panel = stopBounds?.intersect(bounds);
      final regions = panel == null || panel.isEmpty
          ? [bounds]
          : [
              Rect.fromLTRB(bounds.left, bounds.top, bounds.right, panel.top),
              Rect.fromLTRB(
                bounds.left,
                panel.bottom,
                bounds.right,
                bounds.bottom,
              ),
              Rect.fromLTRB(bounds.left, bounds.top, panel.left, bounds.bottom),
              Rect.fromLTRB(
                panel.right,
                bounds.top,
                bounds.right,
                bounds.bottom,
              ),
            ];
      regions.sort(
        (a, b) => (b.width * b.height).compareTo(a.width * a.height),
      );
      for (final region in regions) {
        if (region.width < 4 || region.height < 4) continue;
        if (identical(_resolve(region.center, frame), target)) {
          yield (target: target, bounds: region);
          break;
        }
      }
    }
  }

  static bool isResumeRequest(String text) => const {
    'continue',
    'continue your task',
    'continue the task',
    'try again',
    'retry',
    '继续',
    '继续任务',
    '重试',
    'teruskan',
    'cuba lagi',
  }.contains(text.trim().toLowerCase().replaceFirst(RegExp(r'[.!。！]+$'), ''));

  String? _lastGoal;
  Future<void> run(String goal, {bool settleViewport = false}) async {
    if (active || goal.trim().isEmpty || goal.length > 4000) return;
    final user = identity();
    if (user == null) {
      stop('Sign in to use AI Agent.');
      return;
    }
    if (_recorder != null && _recorderUser != user) {
      stop('Open AI Agent from the customer navigation bar.');
      return;
    }
    if (isResumeRequest(goal)) {
      if (_runUser != user || _lastGoal == null) {
        stop('Describe the booking or service you want help with.');
        return;
      }
      goal = _lastGoal!;
    }
    _lastGoal = goal.trim();
    final epoch = ++_epoch;
    final runId = CustomerTransactionService.newRequestId();
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    _deadline = deadline;
    _runUser = user;
    final history = <Map<String, dynamic>>[];
    result = '';
    question = '';
    _record('goal', goal.trim());
    step = 0;
    var questions = 0;
    _phase(AgentState.thinking, 'Looking at the screen…');
    var unchanged = 0;
    try {
      if (settleViewport) {
        // Activate immediately so Stop cancels even while the keyboard closes.
        await Future<void>.delayed(const Duration(milliseconds: 400));
        if (!_valid(epoch, user)) return;
      }
      while (_valid(epoch, user) &&
          step < 12 &&
          DateTime.now().isBefore(deadline)) {
        await _waitForPanel(epoch, user);
        if (!_valid(epoch, user)) return;
        final surface = AgentSurface.current;
        if (surface == null ||
            !{
              'explore',
              'services',
              'provider',
              'booking_form',
              'bookings',
              'booking_detail',
              'date_picker',
              'address_picker',
            }.contains(surface.widget.name)) {
          stop('This screen needs your control.');
          return;
        }
        if (!surface.widget.ready) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        _phase(AgentState.thinking, 'Looking at the screen…');
        final frame = await capture.capture();
        viewport = frame.viewport;
        if (!_valid(epoch, user)) return;
        if (!identical(surface, AgentSurface.current)) continue;
        final targets = _targets(frame);
        final list = surface.listPosition;
        final observedOffset = list?.pixels;
        final payload = {
          if (list != null)
            'scroll_state': {
              'up': list.extentBefore > 1,
              'down': list.extentAfter > 1,
            },
          'run_id': runId,
          'step': ++step,
          'goal': goal.trim(),
          'locale': AppLanguage.instance.code,
          'screen': surface.widget.name,
          'local_choices': surface.widget.localChoices,
          if (surface.widget.bookingSelection != null)
            'booking_selection': surface.widget.bookingSelection,
          'image': base64Encode(frame.jpeg),
          'targets': targets.take(80).map((entry) {
            final t = entry.target;
            final b = entry.bounds;
            final tl = AgentAction.normalize(b.topLeft, frame.viewport),
                br = AgentAction.normalize(b.bottomRight, frame.viewport);
            return {
              'label': t.widget.label.length > 180
                  ? t.widget.label.substring(0, 180)
                  : t.widget.label,
              'capability': t.widget.capability.name,
              'bounds': [tl.dx, tl.dy, br.dx, br.dy],
            };
          }).toList(),
          'history': history
              .skip(history.length > 12 ? history.length - 12 : 0)
              .toList(),
          if (stopBounds != null)
            'blocked_bounds': [
              AgentAction.normalize(
                stopBounds!.intersect(frame.viewport).topLeft,
                frame.viewport,
              ).dx,
              AgentAction.normalize(
                stopBounds!.intersect(frame.viewport).topLeft,
                frame.viewport,
              ).dy,
              AgentAction.normalize(
                stopBounds!.intersect(frame.viewport).bottomRight,
                frame.viewport,
              ).dx,
              AgentAction.normalize(
                stopBounds!.intersect(frame.viewport).bottomRight,
                frame.viewport,
              ).dy,
            ],
        };
        notifyListeners();
        final action = AgentAction.parse(await predict(payload));
        if (!_valid(epoch, user)) return;
        if (DateTime.now().isAfter(deadline)) break;
        // Paging only moves the observed list. It never taps an item, even when
        // the overlay covers the middle of the page or the footer is pinned.
        if (action.action == 'scroll_down' || action.action == 'scroll_up') {
          await _waitForPanel(epoch, user);
          if (!_valid(epoch, user)) return;
          if (list == null) {
            throw const FormatException('This list is unavailable.');
          }
          if (!identical(surface, AgentSurface.current) ||
              !surface.widget.ready ||
              !identical(list, surface.listPosition) ||
              list.pixels != observedOffset) {
            continue;
          }
          final direction = action.action == 'scroll_down' ? 1 : -1;
          final next = (list.pixels + direction * list.viewportDimension * .78)
              .clamp(list.minScrollExtent, list.maxScrollExtent)
              .toDouble();
          final moved = (next - list.pixels).abs() > 1;
          if (moved) {
            _phase(AgentState.executing, action.rationale);
            list.jumpTo(next);
            await WidgetsBinding.instance.endOfFrame;
            if (!_valid(epoch, user)) return;
            _record('progress', action.rationale);
          }
          unchanged = moved ? 0 : unchanged + 1;
          history.add({
            'action': action.action,
            'result': moved
                ? 'List paged. Inspect the newly visible content.'
                : 'Already at the end in that direction. Choose another action.',
          });
          if (unchanged >= 2) {
            stop('No more content in that direction.');
            return;
          }
          continue;
        }
        // A response applies only to exactly the pixels/geometry it observed.
        final current = await capture.capture();
        if (!_valid(epoch, user)) return;
        if (!identical(surface, AgentSurface.current) ||
            !frame.matches(current)) {
          history.add({
            'action': 'stale',
            'result': 'Screen changed; no action executed.',
          });
          continue;
        }
        if (action.action == 'ask_user') {
          if (++questions > 3) {
            stop('Please continue this task yourself.');
            return;
          }
          cursor.value = null;
          question = action.rationale;
          final pendingAnswer = Completer<String?>();
          _answer = pendingAnswer;
          _record('question', question);
          _phase(AgentState.waiting, 'Waiting for your answer');
          final remaining = deadline.difference(DateTime.now());
          final reply = await pendingAnswer.future.timeout(
            remaining.isNegative ? Duration.zero : remaining,
            onTimeout: () => null,
          );
          if (identical(_answer, pendingAnswer)) _answer = null;
          if (!_valid(epoch, user)) return;
          if (reply == null) {
            stop('Reply time expired. Start AI Agent again when ready.');
            return;
          }
          _record('reply', reply);
          history.add({
            'action': 'ask_user',
            'question': question,
            'reply': reply,
          });
          question = '';
          _phase(AgentState.thinking, 'Looking at the screen…');
          await Future<void>.delayed(const Duration(milliseconds: 400));
          continue;
        }
        if (action.action == 'done' || action.action == 'handoff') {
          stop(action.rationale);
          return;
        }
        final point = AgentAction.toViewport(action.target!, frame.viewport);
        if (stopBounds?.contains(point) == true) {
          stop('This control needs your attention.');
          return;
        }
        final target = _resolve(point, frame);
        if (action.action != 'drag_scroll' &&
            !surface.widget.localChoices &&
            target == null) {
          stop('AI Agent could not safely identify that control.');
          return;
        }
        if (target?.widget.capability == AgentCapability.handoff) {
          stop('Please review and confirm this action yourself.');
          return;
        }
        if (action.action == 'input_text' &&
            (target?.widget.capability != AgentCapability.input ||
                target?.widget.controller == null ||
                action.text.length > target!.widget.maxLength)) {
          stop('This text field needs your control.');
          return;
        }
        final end = action.end == null
            ? null
            : AgentAction.toViewport(action.end!, frame.viewport);
        if (end != null && !_safeDrag(point, end, frame)) {
          stop('AI Agent could not safely scroll here.');
          return;
        }
        await _waitForPanel(epoch, user);
        if (!_valid(epoch, user)) return;
        _phase(AgentState.executing, action.rationale);
        await moveCursor?.call(point);
        if (!_valid(epoch, user)) return;
        // Layout may change during the cursor tween. Never tap the replacement.
        await _waitForPanel(epoch, user);
        if (!_valid(epoch, user)) return;
        final arrived = await capture.capture();
        if (!_valid(epoch, user)) return;
        if (!frame.matches(arrived) ||
            !identical(surface, AgentSurface.current)) {
          continue;
        }
        if (stopBounds?.contains(point) == true) continue;
        if (target != null && !identical(_resolve(point, frame), target)) {
          continue;
        }
        if (end != null) {
          if (!_safeDrag(point, end, frame)) continue;
          await _drag(point, end, frame.viewId, () => _valid(epoch, user));
        } else {
          await tapRipple?.call();
          if (!_valid(epoch, user)) return;
          _tap(point, frame.viewId);
          if (action.action == 'input_text' &&
              target!.mounted &&
              _valid(epoch, user)) {
            target.widget.controller!.value = TextEditingValue(
              text: action.text,
              selection: TextSelection.collapsed(offset: action.text.length),
            );
            target.widget.onInput?.call(action.text);
            FocusManager.instance.primaryFocus?.unfocus();
          }
        }
        if (!_valid(epoch, user)) return;
        await Future<void>.delayed(const Duration(milliseconds: 750));
        if (!_valid(epoch, user)) return;
        if (AgentSurface.current == null) {
          stop('Continue on this screen yourself.');
          return;
        }
        final after = await capture.capture();
        if (!_valid(epoch, user)) return;
        final changed = !frame.matches(after);
        if (changed) _record('progress', action.rationale);
        unchanged = changed ? 0 : unchanged + 1;
        history.add({
          'action': action.action,
          'rationale': action.rationale,
          'result': changed
              ? 'Screen changed; inspect the next screenshot.'
              : 'No visible change.',
        });
        if (unchanged >= 2) {
          stop('The screen is not changing. Please take control.');
          return;
        }
      }
      if (_valid(epoch, user)) {
        stop(
          'Step or time limit reached. Review the screen before continuing.',
        );
      }
    } catch (e) {
      if (_valid(epoch, user)) {
        stop(
          e is FormatException
              ? e.message
              : 'AI Agent could not continue. Please try again.',
        );
      }
    } finally {
      if (!_disposed && epoch == _epoch && identity() != user) {
        stop('Your sign-in changed. AI Agent stopped.');
      }
    }
  }

  AgentTargetState? _resolve(Offset point, AgentFrame frame) {
    final hit = HitTestResult();
    GestureBinding.instance.hitTestInView(hit, point, frame.viewId);
    // Deepest explicit target wins; protects nested final-action controls.
    for (final entry in hit.path) {
      for (final target in AgentTarget.targets) {
        if (target.bounds?.contains(point) == true &&
            identical(entry.target, target.box)) {
          return target;
        }
      }
    }
    return null;
  }

  bool _safeDrag(Offset start, Offset end, AgentFrame frame) {
    final v = frame.viewport;
    final body = Rect.fromLTRB(
      v.left + 12,
      v.top + 100,
      v.right - 12,
      v.bottom - 110,
    );
    return body.contains(start) &&
        body.contains(end) &&
        (start.dx - end.dx).abs() < v.width * .15 &&
        (start.dy - end.dy).abs() >= 30 &&
        stopBounds?.contains(start) != true &&
        stopBounds?.contains(end) != true &&
        (stopBounds == null ||
            !Rect.fromPoints(start, end).inflate(8).overlaps(stopBounds!));
  }

  void _tap(Offset p, int view) {
    final binding = GestureBinding.instance;
    binding.handlePointerEvent(
      PointerDownEvent(pointer: pointerId, position: p, viewId: view),
    );
    binding.handlePointerEvent(
      PointerUpEvent(pointer: pointerId, position: p, viewId: view),
    );
  }

  Future<void> _drag(
    Offset from,
    Offset to,
    int view,
    bool Function() valid,
  ) async {
    final binding = GestureBinding.instance;
    binding.handlePointerEvent(
      PointerDownEvent(pointer: pointerId, position: from, viewId: view),
    );
    var previous = from;
    try {
      for (var i = 1; i <= 24; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (!valid()) return;
        final next = Offset.lerp(
          from,
          to,
          Curves.easeInOutCubic.transform(i / 24),
        )!;
        cursor.value = next;
        binding.handlePointerEvent(
          PointerMoveEvent(
            pointer: pointerId,
            position: next,
            delta: next - previous,
            viewId: view,
            timeStamp: Duration(milliseconds: i * 20),
          ),
        );
        previous = next;
      }
      binding.handlePointerEvent(
        PointerUpEvent(
          pointer: pointerId,
          position: to,
          viewId: view,
          timeStamp: const Duration(milliseconds: 500),
        ),
      );
    } finally {
      if (!valid()) {
        binding.handlePointerEvent(
          PointerCancelEvent(
            pointer: pointerId,
            position: previous,
            viewId: view,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    if (_answer?.isCompleted == false) _answer!.complete(null);
    _disposed = true;
    _epoch++;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    WidgetsBinding.instance.removeObserver(this);
    cursor.dispose();
    super.dispose();
  }
}
