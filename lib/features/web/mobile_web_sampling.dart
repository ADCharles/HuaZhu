import 'dart:async';

import 'package:flutter/widgets.dart';

typedef MobileWebRead = Future<void> Function(bool Function() current);

/// Coalesces notifications after layout and keeps at most one trailing read.
class MobileWebSampling {
  MobileWebSampling(this._read);

  final MobileWebRead _read;
  int _generation = 0;
  bool _pending = false;
  bool _scheduled = false;
  int? _readingGeneration;
  bool get _reading => _readingGeneration != null;
  bool _stale = false;

  void request() {
    _stale = false;
    _pending = true;
    _schedule();
  }

  void scrolling() {
    if (_stale) return;
    reset();
    _stale = true;
  }

  void beforeMenu({required bool hasFrame}) {
    if (_stale || (!hasFrame && !_pending && _readingGeneration != _generation)) {
      request();
    }
  }

  void afterScroll() {
    // The document already waited for scrollend (or its idle fallback).
    // The native read also waits for a committed visual state.
    if (_reading) _generation++;
    request();
  }

  void reset() {
    _stale = false;
    _generation++;
    _pending = false;
  }

  void _schedule() {
    if (!_pending || _scheduled || _reading) return;
    _scheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      if (_pending && !_reading) unawaited(_run());
    });
    binding.ensureVisualUpdate();
  }

  Future<void> _run() async {
    _pending = false;
    final generation = _generation;
    _readingGeneration = generation;
    try {
      await _read(() => generation == _generation);
    } finally {
      _readingGeneration = null;
      _schedule();
    }
  }
}
