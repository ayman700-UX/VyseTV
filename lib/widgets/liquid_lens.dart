// VyseTV's own glass (core/liquid.dart: the look; widgets/liquid.dart: where it is used): a drop of
// clear liquid that shows, and bends, whatever has been painted under it.
//
// One lens draws it everywhere, assets/shaders/ui/liquid_lens.frag. What differs is how the lens
// comes by the page:
//
// - Impeller (iPhone, Mac and most Android phones) hands a shader what is behind it.
// - The older renderer (Windows and Linux) does not, so there [_LensLayer] takes a picture of what
//   was painted before it in the same frame, only as large as the drop, and looks through that.
//
// A phone too slow for it is found out while it is used ([LiquidPace]) and gets paint.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../core/liquid.dart';
import '../core/theme.dart';
import '../data/app_settings.dart';

/// The drop itself, filling its box; what is on it is somebody else's.
class LiquidDrop extends StatefulWidget {
  const LiquidDrop({super.key, required this.radius, this.body, this.other, this.merge = 0, this.dense = .15, this.shown = 1, this.dark = false, this.clear = false, this.follow, this.bend = 1, this.seen = 1, this.split = 1, this.light = 1});
  final double radius;

  /// The drop within the box, when it is not all of it (one that is moving inside a page-sized
  /// box, already cut to its outline: [liquidOutline]).
  final Rect? body;

  /// A second drop it melts into, and how far the two reach for each other.
  final RRect? other;
  final double merge;

  /// 0 as clear as water, 1 as cloudy as it gets: more where there is more to read on it.
  final double dense;
  final double shown;

  /// Over a picture: a dark page's glass whatever the app's colours.
  final bool dark;

  /// Nothing but a lens: neither blur nor tint (what slides over a control).
  final bool clear;

  /// How strongly its rim bends next to the others, and how large the page is seen through it (over
  /// 1 smaller, under 1 larger).
  final double bend, seen;

  /// How far the colours part at its rim, and how bright its edge is, next to the others.
  final double split, light;

  /// Where [body] is, asked as it is painted: for one that rides on something painted just before
  /// it (a slider's thumb), which alone knows. Null: nowhere now.
  final Rect? Function()? follow;

  @override
  State<LiquidDrop> createState() => _LiquidDropState();
}

class _LiquidDropState extends State<LiquidDrop> {
  @override
  void initState() {
    super.initState();
    LiquidLens.load();
    LiquidPace.watch(1);
  }

  @override
  void dispose() {
    LiquidPace.watch(-1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: LiquidLens.changes,
    builder: (context, _) {
      final day = VyseColors.light && !widget.dark;
      if (LiquidLens.painted) {
        if (widget.clear) return const SizedBox.expand();
        final paint = Liquid.paint(day: day, dense: widget.dense);
        return DecoratedBox(
          decoration: BoxDecoration(color: paint.withValues(alpha: paint.a * widget.shown), borderRadius: widget.body == null ? BorderRadius.circular(widget.radius) : null),
          child: const SizedBox.expand(),
        );
      }
      return _Lens(LiquidLens.ready.value!, widget, day);
    },
  );
}

/// The outline of [a] run together with [b], as the lens draws them.
Path liquidOutline(RRect a, RRect? b, double merge) {
  if (b == null || b.width < 1 || b.height < 1) return Path()..addRRect(a);
  final k = math.max(merge, .001);
  double box(RRect r, double x, double y) {
    final c = math.min(r.tlRadiusX, r.shortestSide / 2);
    final qx = (x - r.center.dx).abs() - r.width / 2 + c, qy = (y - r.center.dy).abs() - r.height / 2 + c;
    final ox = math.max(qx, 0.0), oy = math.max(qy, 0.0);
    return math.min(math.max(qx, qy), 0) + math.sqrt(ox * ox + oy * oy) - c;
  }

  double drop(double x, double y) {
    final d = box(a, x, y), e = box(b, x, y);
    final h = (.5 + .5 * (e - d) / k).clamp(0.0, 1.0);
    return e + (d - e) * h - k * h * (1 - h);
  }

  // cut across the way from one to the other: every cut is one piece
  final across = (a.center.dx - b.center.dx).abs() > (a.center.dy - b.center.dy).abs();
  double at(double along, double side) => across ? drop(along, side) : drop(side, along);
  final all = a.outerRect.expandToInclude(b.outerRect).inflate(k / 4 + 1);
  final from = across ? all.left : all.top, to = across ? all.right : all.bottom;
  final low = across ? all.top : all.left, high = across ? all.bottom : all.right;
  final ca = across ? a.center.dy : a.center.dx, cb = across ? b.center.dy : b.center.dx;
  final path = Path(), one = <Offset>[], two = <Offset>[];
  void close() {
    if (one.length > 1) path.addPolygon([...one, ...two.reversed], true);
    one.clear();
    two.clear();
  }

  final end = math.min(400.0, (to - from) / 1.0).ceil();
  for (var i = 0; i <= end; i++) {
    final y = from + (to - from) * i / end;
    var x = ca, least = at(y, ca);
    for (final t in [cb, (ca + cb) / 2]) {
      final v = at(y, t);
      if (v < least) (x, least) = (t, v);
    }
    if (least >= 0) {
      close();
      continue;
    }
    double edge(double out) {
      var inside = x, outside = out;
      for (var n = 0; n < 11; n++) {
        final m = (inside + outside) / 2;
        at(y, m) < 0 ? inside = m : outside = m;
      }
      return inside;
    }

    final l = edge(low), r = edge(high);
    one.add(across ? Offset(y, l) : Offset(l, y));
    two.add(across ? Offset(y, r) : Offset(r, y));
  }
  close();
  return path;
}

/// The lens's program: loaded once, when the first drop is.
abstract final class LiquidLens {
  static const _asset = 'assets/shaders/ui/liquid_lens.frag';
  static final ready = ValueNotifier<ui.FragmentProgram?>(null);
  static bool _asked = false, _heard = false;

  /// Whether the renderer hands a shader what is behind it; if not, it is taken a picture of.
  static bool get handed => ui.ImageFilter.isShaderFilterSupported;

  /// Whether a drop is painted here, not live glass. (A phone on the older renderer has enough to
  /// do as it is, unless it is asked for it.)
  static bool get painted => ready.value == null || Liquid.paintedOnly || LiquidPace.slow.value || (Liquid.handheld && !handed && AppSettings.glassQuality.value == 'auto');

  /// Anything a drop is drawn from.
  static final Listenable changes = Listenable.merge([ready, LiquidPace.slow, Liquid.tuned]);

  /// How many colours the edge is split into.
  static int get looks => switch (AppSettings.glassQuality.value) { 'high' => 11, 'ultra' => 16, _ => 7 };

  static Future<void> load() async {
    if (!_heard) {
      _heard = true;
      Listenable.merge([AppSettings.glassQuality, AppSettings.glassKeep]).addListener(LiquidPace.again);
    }
    if (_asked) return;
    _asked = true;
    try {
      ready.value = await ui.FragmentProgram.fromAsset(_asset);
    } catch (e) {
      debugPrint('Liquid Glass: no lens on this renderer ($e)');
    }
  }
}

/// Watches how a phone keeps up while there is live glass on screen. One that misses its frames
/// for seconds on end gets painted glass until the app is next started: smooth comes first.
abstract final class LiquidPace {
  static final slow = ValueNotifier<bool>(false);
  static const _run = 120;
  static int _drops = 0, _seen = 0, _late = 0, _bad = 0;
  static bool _on = false;

  static void watch(int by) {
    _drops += by;
    final want = _drops > 0 && Liquid.handheld && !slow.value;
    if (want == _on) return;
    _on = want;
    _seen = _late = 0;
    want ? SchedulerBinding.instance.addTimingsCallback(took) : SchedulerBinding.instance.removeTimingsCallback(took);
  }

  /// [times], as the engine reports them. Two bad runs in a row settle it: one can be a page
  /// opening.
  static void took(List<ui.FrameTiming> times) {
    final rate = WidgetsBinding.instance.platformDispatcher.views.firstOrNull?.display.refreshRate ?? 60;
    judge([for (final t in times) t.rasterDuration.inMicroseconds], rate <= 0 ? 60 : rate);
  }

  static void judge(List<int> raster, double rate) {
    if (AppSettings.glassKeep.value) return;
    // (a 120 Hz screen that falls to 60 while scrolling is still smooth: 60 is what must hold)
    final most = 1e6 / math.min(rate, 72) * 1.05;
    for (final us in raster) {
      _seen++;
      if (us > most) _late++;
      if (_seen < _run) continue;
      _bad = _late > _run * .3 ? _bad + 1 : 0;
      _seen = _late = 0;
      if (_bad < 2 || slow.value) continue;
      slow.value = true;
      debugPrint('Liquid Glass: this phone cannot keep up with it; painted from here on');
    }
  }

  /// Another quality, or told to go on: it is given its chance again.
  static void again() {
    slow.value = false;
    _seen = _late = _bad = 0;
    watch(0);
  }

  @visibleForTesting
  static void debugReset() => again();
}

// ───────────────────────── The lens ─────────────────────────

class _Lens extends LeafRenderObjectWidget {
  const _Lens(this.program, this.drop, this.day);
  final ui.FragmentProgram program;
  final LiquidDrop drop;
  final bool day;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLens(this);

  @override
  void updateRenderObject(BuildContext context, _RenderLens renderObject) => renderObject.look = this;
}

class _RenderLens extends RenderBox {
  _RenderLens(this._look);

  _Lens _look;
  set look(_Lens to) {
    _look = to;
    markNeedsPaint();
  }

  final _lens = LayerHandle<_LensLayer>();
  final _clip = LayerHandle<ClipRRectLayer>();

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  bool hitTestSelf(Offset position) => false;

  @override
  void paint(PaintingContext context, Offset offset) {
    final drop = _look.drop;
    if (size.isEmpty || drop.shown <= 0) return;
    final rides = drop.follow?.call();
    if (drop.follow != null && rides == null) return;
    final inside = rides ?? drop.body;
    void lens(PaintingContext context, Offset offset) {
      final layer = _lens.layer ??= _LensLayer();
      layer
        ..look = _look
        ..body = (inside ?? Offset.zero & size).shift(offset)
        ..other = drop.other?.shift(offset);
      context.pushLayer(layer, (_, _) {}, offset);
    }

    if (inside != null && (!drop.clear || drop.other != null)) return lens(context, offset);
    final body = inside ?? Offset.zero & size;
    final round = RRect.fromRectAndRadius(body, Radius.circular(math.min(drop.radius, body.shortestSide / 2)));
    Liquid.shadow(context.canvas, Path()..addRRect(round.shift(offset)), strength: drop.shown * (drop.clear ? .6 : 1));
    _clip.layer = context.pushClipRRect(true, offset, body, round, lens, oldLayer: _clip.layer);
  }

  @override
  void dispose() {
    _lens.layer = null;
    _clip.layer = null;
    super.dispose();
  }
}

/// The page behind, through the shader. The shader is told where on the screen the drop is, in
/// real pixels, and that is only known as the frame is put together: a drop moves with whatever
/// it is in (a sheet sliding up, a dialog growing) without being painted again.
class _LensLayer extends ContainerLayer {
  late _Lens look;
  late Rect body;
  RRect? other;

  List<double>? _told;
  ui.ImageFilter? _filter, _haze;
  double _hazy = -1;
  ui.FragmentShader? _shader;
  ui.EngineLayer? _soft;
  final _spent = <void Function()>[];

  @override
  bool get alwaysNeedsAddToScene => true;

  List<ContainerLayer> _above() {
    final above = <ContainerLayer>[];
    for (ContainerLayer? l = parent; l != null; l = l.parent) {
      above.add(l);
    }
    return above;
  }

  @override
  void addToScene(ui.SceneBuilder builder) {
    final above = _above();
    // where the children of each layer above are drawn, the outermost first
    final places = <Matrix4>[];
    final m = Matrix4.identity();
    for (var i = above.length - 1; i >= 0; i--) {
      above[i].applyTransform(i == 0 ? this : above[i - 1], m);
      places.add(m.clone());
    }
    final drop = look.drop, dense = drop.dense, panel = dense >= .35, clear = drop.clear;
    final at = MatrixUtils.transformRect(m, body);
    if (at.isEmpty || !at.isFinite) return;
    final px = body.width <= 0 ? 1.0 : at.width / body.width; // (a point, in pixels, as drawn now)

    // how blurred the page is behind it
    final sigma = clear
        ? 0.0
        : (panel ? ui.lerpDouble(5, 14, dense)! * Liquid.of(AppSettings.glassPanelBlur) : ui.lerpDouble(1, 4, (dense / .15).clamp(0.0, 1.0))! * Liquid.of(AppSettings.glassBlur)) * drop.shown;

    if (LiquidLens.handed) {
      final told = _tell(at, m, px, Offset.zero);
      if (_filter == null || !_same(told)) {
        _told = told;
        final shader = look.program.fragmentShader();
        for (final (i, v) in told.indexed) {
          shader.setFloat(i + 2, v); // (the first two are the page's size, which the engine sets)
        }
        _filter = ui.ImageFilter.shader(shader);
      }
      if (sigma > .05) {
        if (sigma != _hazy) {
          _hazy = sigma;
          _haze = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.mirror);
        }
        final soft = builder.pushBackdropFilter(_haze!, oldLayer: _soft as ui.BackdropFilterEngineLayer?);
        builder.pop();
        _soft?.dispose();
        _soft = soft;
      }
      engineLayer = builder.pushBackdropFilter(_filter!, oldLayer: engineLayer as ui.BackdropFilterEngineLayer?);
      addChildrenToScene(builder);
      builder.pop();
      return;
    }

    // ── the older renderer: a picture of what lies under it ──
    for (final f in _spent) {
      f();
    }
    _spent.clear();
    var all = at;
    if (other case final o?) all = all.expandToInclude(MatrixUtils.transformRect(m, o.outerRect)).inflate(drop.merge * px / 4);
    // (a little round it, for the blur; the lens itself only ever looks inwards)
    final room = (sigma * px * 2).ceilToDouble() + 2;
    final screen = above.isEmpty ? all : all.inflate(room);
    final from = Offset(screen.left.floorToDouble(), screen.top.floorToDouble());
    final w = (screen.right - from.dx).ceil(), h = (screen.bottom - from.dy).ceil();
    if (w < 1 || h < 1 || w > 8192 || h > 8192) return;
    var page = _under(above, places, from, w, h);
    if (sigma > .05) {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImage(page, Offset.zero, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma * px, sigmaY: sigma * px, tileMode: TileMode.clamp));
      final picture = recorder.endRecording();
      final hazy = picture.toImageSync(w, h);
      picture.dispose();
      _spent.add(page.dispose);
      page = hazy;
    }
    _spent.add(page.dispose);
    final shader = _shader ??= look.program.fragmentShader();
    shader
      ..setFloat(0, w.toDouble())
      ..setFloat(1, h.toDouble());
    // (smooth between pixels. Asked for this way because the older Flutter of a TV's build, which
    // never comes here, does not know the word and would not compile it)
    Function.apply(shader.setImageSampler, [0, page], const {#filterQuality: FilterQuality.low});
    for (final (i, v) in _tell(at, m, px, from).indexed) {
      shader.setFloat(i + 2, v);
    }
    final back = Matrix4.tryInvert(m);
    if (back == null) return;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..transform(back.storage)
      ..translate(from.dx, from.dy)
      ..drawRect(all.shift(-from).inflate(1), Paint()..shader = shader);
    final picture = recorder.endRecording();
    _spent.add(picture.dispose);
    // (a layer of its own, so that glass over this one can look through it in turn)
    engineLayer = builder.pushOffset(0, 0, oldLayer: engineLayer as ui.OffsetEngineLayer?);
    builder.addPicture(Offset.zero, picture);
    addChildrenToScene(builder);
    builder.pop();
  }

  bool _same(List<double> told) {
    final was = _told;
    if (was == null || was.length != told.length) return false;
    for (var i = 0; i < told.length; i++) {
      if ((told[i] - was[i]).abs() >= .002) return false;
    }
    return true;
  }

  /// What the shader is told, but for the page's size, in pixels from [from].
  List<double> _tell(Rect at, Matrix4 m, double px, Offset from) {
    final drop = look.drop, dense = drop.dense, day = look.day, clear = drop.clear;
    final half = Size(at.width / 2, at.height / 2);
    final o = other == null ? null : MatrixUtils.transformRect(m, other!.outerRect);
    // the dome belongs to the drop's own size, up to that of a large button: a panel has the rim
    // of one, not a slope half across it
    final r = clear ? half.shortestSide : math.min(half.shortestSide, 62 * px);
    final wide = Liquid.of(AppSettings.glassEdge);
    final rim = math.max(1.0, math.min(half.shortestSide, r * (clear ? .34 : .44) * wide));
    final pull = r * drop.bend * (clear ? .94 : 1) * math.min(1.8, math.sqrt(math.max(wide, .1))) * Liquid.of(AppSettings.glassBend) * drop.shown;
    final tint = Liquid.of(AppSettings.glassTint), stain = clear ? null : Liquid.stain, light = Liquid.lightFrom;
    final hold = clear ? 0.0 : (day ? math.min(.96, ui.lerpDouble(.42, .72, dense)! * tint) : ui.lerpDouble(.62, 1.5, dense)! * tint);
    return [
      at.center.dx - from.dx, at.center.dy - from.dy, half.width, half.height, //
      (o?.center.dx ?? 0) - from.dx, (o?.center.dy ?? 0) - from.dy, (o?.width ?? 0) / 2, (o?.height ?? 0) / 2,
      math.min(drop.radius * px, half.shortestSide), o == null ? 0 : math.min(other!.tlRadiusX * px, o.shortestSide / 2), drop.merge * px, px,
      rim, pull, (clear ? .015 : .13) * drop.split * Liquid.of(AppSettings.glassSplit), clear || o != null ? 1 + (drop.seen - 1) * drop.shown : 1 - .02 * Liquid.of(AppSettings.glassZoom),
      day ? 0 : (clear ? .1 * drop.light : ui.lerpDouble(.055, .075, dense)! * tint), hold, clear ? 1 : 1 + .25 * Liquid.of(AppSettings.glassRich) - (AppSettings.glassRich.value < 100 ? 1 - Liquid.of(AppSettings.glassRich) : 0), Liquid.of(AppSettings.glassBright),
      Liquid.of(AppSettings.glassLight) * drop.light, (day ? .3 : .16) * Liquid.of(AppSettings.glassRound), r * (clear ? .27 : .3), day ? 1 : 0,
      stain?.r ?? 0, stain?.g ?? 0, stain?.b ?? 0, stain?.a ?? 0, //
      light.dx, light.dy, LiquidLens.looks.toDouble(), drop.shown,
    ];
  }

  /// What was painted before this layer in the frame being put together, [w] by [h] pixels from
  /// [from]: on the way down to it, everything that comes before the next step.
  ui.Image _under(List<ContainerLayer> above, List<Matrix4> places, Offset from, int w, int h) {
    final scene = ui.SceneBuilder();
    for (var i = above.length - 1, n = 0; i >= 0; i--, n++) {
      final Layer next = i == 0 ? this : above[i - 1];
      Layer? first = next;
      while (first!.previousSibling != null) {
        first = first.previousSibling;
      }
      if (identical(first, next)) continue;
      scene.pushTransform((Matrix4.translationValues(-from.dx, -from.dy, 0)..multiply(places[n])).storage);
      for (Layer? l = first; l != null && !identical(l, next); l = l.nextSibling) {
        _again(scene, l);
      }
      scene.pop();
    }
    final built = scene.build();
    try {
      return built.toImageSync(w, h);
    } finally {
      built.dispose();
    }
  }

  static void _again(ui.SceneBuilder scene, Layer l) {
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    final made = l.engineLayer;
    if (made != null) {
      scene.addRetained(made);
    } else if (l is PictureLayer) {
      if (l.picture case final p?) scene.addPicture(Offset.zero, p);
    } else if (l is TextureLayer) {
      scene.addTexture(l.textureId, offset: l.rect.topLeft, width: l.rect.width, height: l.rect.height, freeze: l.freeze, filterQuality: l.filterQuality);
    } else if (l is ContainerLayer) {
      for (Layer? c = l.firstChild; c != null; c = c.nextSibling) {
        _again(scene, c);
      }
    }
  }

  @override
  void dispose() {
    for (final f in _spent) {
      f();
    }
    _spent.clear();
    _soft?.dispose();
    _shader?.dispose();
    super.dispose();
  }
}
