import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class ErrorNotifications {
  static final messages = ValueNotifier<Map<int, String>>({});
  static final closing = ValueNotifier<Set<int>>({});
  static final Map<int, Timer> _timers = {};
  static int _next = 0;
  static final Map<int, VoidCallback> retries = {};

  static void _update(VoidCallback callback) {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => callback());
    } else {
      callback();
    }
  }

  static void show(Object? error, {VoidCallback? onRetry}) {
    final text = error?.toString().trim();
    if (text == null || text.isEmpty) return;
    final id = _next++;
    _update(() {
      if (onRetry != null) retries[id] = onRetry;
      messages.value = {id: text, ...messages.value};
      _timers[id] = Timer(const Duration(seconds: 5), () => dismiss(id));
    });
  }

  static void dismiss(int id) => _update(() {
        if (!messages.value.containsKey(id) || closing.value.contains(id)) {
          return;
        }
        _timers.remove(id)?.cancel();
        closing.value = {...closing.value, id};
        _timers[id] = Timer(const Duration(milliseconds: 220), () {
          _timers.remove(id);
          retries.remove(id);
          messages.value = Map.of(messages.value)..remove(id);
          closing.value = Set.of(closing.value)..remove(id);
        });
      });
}

class ErrorNotificationOverlay extends StatelessWidget {
  final Widget child;
  const ErrorNotificationOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 600;
    return Stack(children: [
      child,
      Positioned(
        top: MediaQuery.paddingOf(context).top + 12,
        right: 12,
        left: mobile ? 12 : null,
        child: ValueListenableBuilder<Map<int, String>>(
          valueListenable: ErrorNotifications.messages,
          builder: (context, messages, _) {
            final entries = messages.entries.toList();
            Widget card(MapEntry<int, String> item) => _ErrorCard(
                key: ValueKey(item.key), id: item.key, text: item.value);
            if (entries.isEmpty) return const SizedBox.shrink();
            if (mobile) {
              final visible = entries.take(3).toList();
              return SizedBox(
                  height: 160,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: visible.reversed.map((item) {
                      final index = visible.indexOf(item);
                      return AnimatedPositioned(
                          key: ValueKey(item.key),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          top: index * 10.0,
                          left: index * 5.0,
                          right: index * 5.0,
                          child: IgnorePointer(
                              ignoring: index != 0, child: card(item)));
                    }).toList(),
                  ));
            }
            return SizedBox(
                width: 340,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .8),
                  child: SingleChildScrollView(
                      child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: entries.map(card).toList(),
                  )),
                ));
          },
        ),
      ),
    ]);
  }
}

class _ErrorCard extends StatefulWidget {
  final int id;
  final String text;
  const _ErrorCard({super.key, required this.id, required this.text});
  @override
  State<_ErrorCard> createState() => _ErrorCardState();
}

class _ErrorCardState extends State<_ErrorCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 220));
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  late final Animation<Offset> _slide =
      Tween(begin: const Offset(1, 0), end: Offset.zero).animate(_curve);

  @override
  void initState() {
    super.initState();
    ErrorNotifications.closing.addListener(_changed);
    if (!ErrorNotifications.closing.value.contains(widget.id)) {
      _controller.forward();
    }
  }

  void _changed() {
    if (ErrorNotifications.closing.value.contains(widget.id)) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    ErrorNotifications.closing.removeListener(_changed);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
        sizeFactor: _curve,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: FadeTransition(
            opacity: _curve,
            child: SlideTransition(
              position: _slide,
              child: Material(
                color: const Color(0xFFB3261E),
                elevation: 6,
                borderRadius: BorderRadius.circular(10),
                child: Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14),
                      child: Row(children: [
                        Expanded(
                            child: Text(widget.text,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 14))),
                        if (ErrorNotifications.retries.containsKey(widget.id))
                          TextButton(
                              onPressed: () {
                                final retry =
                                    ErrorNotifications.retries[widget.id];
                                ErrorNotifications.dismiss(widget.id);
                                retry?.call();
                              },
                              child: const Text('Retry',
                                  style: TextStyle(color: Colors.white))),
                        IconButton(
                            onPressed: () =>
                                ErrorNotifications.dismiss(widget.id),
                            icon: const Icon(Icons.close,
                                semanticLabel: 'Dismiss error',
                                color: Colors.white,
                                size: 18)),
                      ]),
                    )),
              ),
            ),
          ),
        ),
      );
}

/// Reports a failed FutureBuilder result once while preserving recovery controls.
class ErrorNotificationFailure extends StatefulWidget {
  final Object error;
  final Widget child;
  const ErrorNotificationFailure(
      {super.key, required this.error, this.child = const SizedBox.shrink()});
  @override
  State<ErrorNotificationFailure> createState() =>
      _ErrorNotificationFailureState();
}

class _ErrorNotificationFailureState extends State<ErrorNotificationFailure> {
  @override
  void initState() {
    super.initState();
    ErrorNotifications.show(widget.error);
  }

  @override
  void didUpdateWidget(ErrorNotificationFailure oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.error, widget.error)) {
      ErrorNotifications.show(widget.error);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
