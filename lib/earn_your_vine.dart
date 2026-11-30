import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class EarnYourVineView extends StatefulWidget {
  const EarnYourVineView({super.key, required this.productiveSeconds});
  final int productiveSeconds;

  @override
  State<EarnYourVineView> createState() => _EarnYourVineViewState();
}

class _EarnYourVineViewState extends State<EarnYourVineView> with SingleTickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();
  late final AnimationController _cloudController;
  bool _firstLayout = true;
  final Set<String> _ownedItems = <String>{};
  int _spentCoins = 0;
  bool _shopLoaded = false;
  int _animalLevel = 0;
  int _flowerLevel = 0;
  int _fruitLevel = 0;
  static const MethodChannel _shopChannel = MethodChannel('focusfeed/earn_time');
  static const List<int> _flowerPrices = [3, 12, 28, 55, 90];
  static const List<String> _flowerNames = ['Flores rosadas', 'Flores azules', 'Flores violetas', 'Flores doradas', 'Flores cristalinas'];
  static const List<int> _fruitPrices = [8, 20, 42, 75, 120];
  static const List<String> _fruitNames = ['Brillo suave', 'Frutos luminosos', 'Frutos arcoíris', 'Aura dorada', 'Frutos mágicos'];
  static const List<int> _animalPrices = [6, 30, 65, 115, 180];
  static const List<String> _animalNames = ['Mariposas', 'Aves', 'Pequeños mamíferos', 'Fauna del bosque', 'Animales especiales'];

  int get _earnedCoins => widget.productiveSeconds ~/ 600;
  int get _coinBalance => math.max(0, _earnedCoins - _spentCoins);
  int get _heightMeters => (2.5 * math.sqrt(widget.productiveSeconds / 60)).floor();

  @override
  void initState() {
    super.initState();
    _cloudController = AnimationController(vsync: this, duration: const Duration(seconds: 42))..repeat();
    _loadShop();
  }

  Future<void> _loadShop() async {
    try {
      final raw = await _shopChannel.invokeMethod<String>('loadVineShop');
      final data = jsonDecode(raw ?? '{}') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _spentCoins = (data['spentCoins'] as num?)?.toInt() ?? 0;
        final oldOwned = (data['ownedItems'] as List<dynamic>? ?? const []).whereType<String>().toSet();
        _animalLevel = ((data['animalLevel'] as num?)?.toInt() ?? (oldOwned.contains('butterflies') ? 1 : 0)).clamp(0, 5).toInt();
        _flowerLevel = ((data['flowerLevel'] as num?)?.toInt() ?? (oldOwned.contains('blue_blossoms') ? 2 : oldOwned.contains('pink_blossoms') ? 1 : 0)).clamp(0, 5).toInt();
        _fruitLevel = ((data['fruitLevel'] as num?)?.toInt() ?? (oldOwned.contains('glowing_fruit') ? 1 : 0)).clamp(0, 5).toInt();
        _ownedItems
          ..clear()
          ..addAll((data['ownedItems'] as List<dynamic>? ?? const []).whereType<String>());
        _shopLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _shopLoaded = true);
    }
  }

  Future<bool> _saveShop(Set<String> owned, int spent, {int? animalLevel}) async {
    try {
      final ok = await _shopChannel.invokeMethod<bool>('saveVineShop', {
        'state': jsonEncode({'spentCoins': spent, 'ownedItems': owned.toList(), 'animalLevel': animalLevel ?? _animalLevel, 'flowerLevel': _flowerLevel, 'fruitLevel': _fruitLevel}),
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _buyAnimalLevel(StateSetter refreshSheet) async {
    if (_animalLevel >= 5) return;
    final price = _animalPrices[_animalLevel];
    if (_coinBalance < price) return;
    final nextLevel = _animalLevel + 1;
    final nextSpent = _spentCoins + price;
    final saved = await _saveShop(_ownedItems, nextSpent, animalLevel: nextLevel);
    if (!mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo guardar la mejora. Inténtalo de nuevo.')));
      return;
    }
    setState(() {
      _animalLevel = nextLevel;
      _spentCoins = nextSpent;
      if (nextLevel == 1) _ownedItems.add('butterflies');
    });
    refreshSheet(() {});
  }

  Future<void> _buyShopItem(Map<String, Object> item, StateSetter refreshSheet) async {
    final id = item['id']! as String;
    final price = item['price']! as int;
    if (_ownedItems.contains(id) || _coinBalance < price) return;
    final nextOwned = Set<String>.from(_ownedItems)..add(id);
    final nextSpent = _spentCoins + price;
    final saved = await _saveShop(nextOwned, nextSpent);
    if (!mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar la compra. Inténtalo de nuevo.')),
      );
      return;
    }
    setState(() {
      _ownedItems
        ..clear()
        ..addAll(nextOwned);
      _spentCoins = nextSpent;
    });
    refreshSheet(() {});
  }

  Future<void> _buyUpgrade(String category, StateSetter refreshSheet) async {
    final level = category == 'flowers' ? _flowerLevel : _fruitLevel;
    final prices = category == 'flowers' ? _flowerPrices : _fruitPrices;
    if (level >= 5) return;
    final price = prices[level];
    if (_coinBalance < price) return;
    final nextLevel = level + 1;
    final nextSpent = _spentCoins + price;
    final saved = await _saveShop(_ownedItems, nextSpent);
    if (!mounted) return;
    if (!saved) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo guardar la mejora. Inténtalo de nuevo.'))); return; }
    setState(() {
      if (category == 'flowers') { _flowerLevel = nextLevel; if (nextLevel == 1) _ownedItems.add('pink_blossoms'); if (nextLevel == 2) _ownedItems.add('blue_blossoms'); }
      else { _fruitLevel = nextLevel; if (nextLevel == 1) _ownedItems.add('glowing_fruit'); }
      _spentCoins = nextSpent;
    });
    refreshSheet(() {});
  }

  Widget _upgradeShopCard(BuildContext context, StateSetter refreshSheet, String category) {
    final flowers = category == 'flowers';
    final level = flowers ? _flowerLevel : _fruitLevel;
    final prices = flowers ? _flowerPrices : _fruitPrices;
    final names = flowers ? _flowerNames : _fruitNames;
    final maxed = level >= 5;
    final price = maxed ? 0 : prices[level];
    final canBuy = !maxed && _shopLoaded && _coinBalance >= price;
    return Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .55), borderRadius: BorderRadius.circular(17)),
      child: Row(children: [
        Container(width: 58, height: 58, decoration: BoxDecoration(gradient: LinearGradient(colors: flowers ? const [Color(0xFFF9D7E8), Color(0xFFE8AFCB)] : const [Color(0xFFFFE7B3), Color(0xFFE7B65D)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(15)), child: Icon(flowers ? Icons.local_florist_rounded : Icons.auto_awesome_rounded, size: 32, color: const Color(0xFF75513D))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(flowers ? 'Flores' : 'Frutos', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          Text('Nivel $level de 5', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
          Text(maxed ? 'Has desbloqueado todas las variedades.' : 'Siguiente: ${names[level]}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 5), ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: level / 5, minHeight: 5)),
        ])), const SizedBox(width: 8),
        if (maxed) const Icon(Icons.check_circle_rounded, color: Color(0xFF45A66A)) else FilledButton.tonal(onPressed: canBuy ? () => _buyUpgrade(category, refreshSheet) : null, child: Text('$price  •')),
      ]),
    );
  }
  Widget _animalShopCard(BuildContext context, StateSetter refreshSheet) {
    final maxed = _animalLevel >= 5;
    final price = maxed ? 0 : _animalPrices[_animalLevel];
    final canBuy = !maxed && _shopLoaded && _coinBalance >= price;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .42), borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: .25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 58, height: 58, decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFBCE8D0), Color(0xFF78B9A0)]), borderRadius: BorderRadius.circular(15)), child: Icon(_animalLevel == 0 ? Icons.flutter_dash_rounded : _animalLevel == 1 ? Icons.air_rounded : _animalLevel == 2 ? Icons.pets_rounded : _animalLevel == 3 ? Icons.forest_rounded : Icons.auto_awesome_rounded, size: 34, color: const Color(0xFF245C4A))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Fauna silvestre', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text('Nivel $_animalLevel de 5', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
            Text(maxed ? 'Has desbloqueado toda la fauna.' : 'Siguiente: ${_animalNames[_animalLevel]}', style: Theme.of(context).textTheme.bodySmall),
          ])),
          if (maxed) const Icon(Icons.check_circle_rounded, color: Color(0xFF45A66A))
          else FilledButton.tonal(onPressed: canBuy ? () => _buyAnimalLevel(refreshSheet) : null, child: Text('$price  •')),
        ]),
        if (_animalLevel > 0) ...[const SizedBox(height: 9), Text('Ya viven aquí: ${_animalNames.take(_animalLevel).join(', ')}', style: Theme.of(context).textTheme.bodySmall)],
        if (!maxed) ...[const SizedBox(height: 7), ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: _animalLevel / 5, minHeight: 6))],
      ]),
    );
  }

  void _openShop() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .72),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text('Tienda de la enredadera', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(16)),
                      child: Row(children: [const Icon(Icons.toll_rounded, size: 18), const SizedBox(width: 6), Text('$_coinBalance', style: const TextStyle(fontWeight: FontWeight.w800))]),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Text('Ganas 1 moneda por cada 10 minutos productivos. El tiempo inactivo no genera monedas.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 14),
                  Flexible(child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: 3,
                    separatorBuilder: (_, _) => const SizedBox(height: 9),
                    itemBuilder: (context, index) {
                      if (index == 0) return _animalShopCard(context, refreshSheet);
                      if (index == 1) return _upgradeShopCard(context, refreshSheet, 'flowers');
                      return _upgradeShopCard(context, refreshSheet, 'fruit');
                      final id = item['id']! as String;
                      final price = item['price']! as int;
                      final owned = _ownedItems.contains(id);
                      final canBuy = _coinBalance >= price && !owned && _shopLoaded;
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: .55), borderRadius: BorderRadius.circular(17)),
                        child: Row(children: [
                          Container(
                            width: 66, height: 66,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Theme.of(context).colorScheme.primaryContainer, Theme.of(context).colorScheme.secondaryContainer],
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Center(child: Icon(
                              item['icon']! as IconData,
                              size: 35,
                              color: id == 'pink_blossoms' ? const Color(0xFFD95F98)
                                : id == 'blue_blossoms' ? const Color(0xFF4789C8)
                                : id == 'butterflies' ? const Color(0xFF9A6CC8)
                                : const Color(0xFFD5A72F),
                            )),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(item['name']! as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(item['description']! as String, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            const SizedBox(height: 3),
                            Text(owned ? 'Adquirido · aparecerá al desbloquear su etapa' : 'Vista previa del adorno', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
                          ])),
                          const SizedBox(width: 8),
                          if (owned)
                            const Icon(Icons.check_circle_rounded, color: Color(0xFF45A66A))
                          else
                            FilledButton.tonal(
                              onPressed: canBuy ? () => _buyShopItem(item, refreshSheet) : null,
                              child: Text('$price  •'),
                            ),
                        ]),
                      );
                    },
                  )),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant EarnYourVineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.productiveSeconds != widget.productiveSeconds) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _followTip());
    }
  }

  void _followTip() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 850),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    _cloudController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hours = widget.productiveSeconds / 3600;
    final stage = _stageFor(hours);
    final next = _nextMilestone(hours);
    final remaining = next == null ? null : ((next - hours) * 3600).ceil();
    final growth = _vineGrowth(widget.productiveSeconds);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stage.name,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      )),
                    const SizedBox(height: 3),
                    Text(stage.subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      )),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: _openShop,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.storefront_rounded, size: 17),
                        const SizedBox(width: 4),
                        Text('$_coinBalance', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                      Text('tienda', style: Theme.of(context).textTheme.labelSmall),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_formatTime(widget.productiveSeconds),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      )),
                    Text('tiempo productivo',
                      style: Theme.of(context).textTheme.labelSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final worldHeight = math.max(constraints.maxHeight, growth + 160).toDouble();
                  final world = SizedBox(
                    width: constraints.maxWidth,
                    height: worldHeight,
                    child: AnimatedBuilder(
                      animation: _cloudController,
                      builder: (context, _) => CustomPaint(
                        painter: _VineWorldPainter(
                          hours: hours,
                          growth: growth,
                          animalLevel: _animalLevel,
                          flowerLevel: _flowerLevel,
                          fruitLevel: _fruitLevel,
                          ownedItems: Set<String>.unmodifiable(_ownedItems),
                          cloudPhase: _cloudController.value,
                        ),
                      ),
                    ),
                  );
                  if (_firstLayout) {
                    _firstLayout = false;
                    WidgetsBinding.instance.addPostFrameCallback((_) => _followTip());
                  }
                  return Stack(
                    children: [
                      SingleChildScrollView(
                        controller: _scroll,
                        physics: const BouncingScrollPhysics(),
                        child: world,
                      ),
                      Positioned(
                        right: 12,
                        top: 12,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xAA102A31),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.swipe_vertical_rounded,
                                    color: Colors.white, size: 16),
                                  SizedBox(width: 6),
                                  Text('Desliza para explorar',
                                    style: TextStyle(color: Colors.white,
                                      fontSize: 11, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Material(
                          color: const Color(0xCC102A31),
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: _followTip,
                            child: const Padding(
                              padding: EdgeInsets.all(11),
                              child: Icon(Icons.north_rounded,
                                color: Colors.white, size: 20),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Row(
            children: [
              const Icon(Icons.eco_rounded, color: Color(0xFF62B879), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Altura: $_heightMeters m  ·  ${remaining == null ? 'Crecimiento ilimitado' : 'Próximo entorno en ${_formatTime(remaining)}'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _formatTime(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (h > 0) return '$h h ${m.toString().padLeft(2, '0')} min';
    return '$m min';
  }

  static _VineStage _stageFor(double hours) {
    if (hours < 1) return const _VineStage('Una nueva semilla', 'Todo comienza en la oscuridad');
    if (hours < 4) return const _VineStage('El primer brote', 'Una pequeña señal de vida bajo la noche');
    if (hours < 12) return const _VineStage('La primera luz', 'El horizonte comienza a iluminarse');
    if (hours < 30) return const _VineStage('A la luz del día', 'La enredadera empieza a fortalecerse');
    if (hours < 80) return const _VineStage('Una planta frondosa', 'Nuevas hojas empiezan a desplegarse');
    if (hours < 160) return const _VineStage('Un jardín en las alturas', 'Aparecen flores y nueva vegetación');
    if (hours < 300) return const _VineStage('Por encima de las nubes', 'El mundo queda cada vez más abajo');
    if (hours < 600) return const _VineStage('Hacia las estrellas', 'La atmósfera comienza a quedar atrás');
    if (hours < 1000) return const _VineStage('Entre las estrellas', 'La enredadera alcanza el espacio');
    return const _VineStage('Nuevos mundos', 'La aventura continúa hacia otros planetas');
  }

  static double? _nextMilestone(double hours) {
    for (final milestone in const [1.0, 4.0, 12.0, 30.0, 80.0, 160.0, 300.0, 600.0, 1000.0]) {
      if (hours < milestone) return milestone;
    }
    return null;
  }
}

class _VineStage {
  const _VineStage(this.name, this.subtitle);
  final String name;
  final String subtitle;
}

double _vineGrowth(int productiveSeconds) {
  // A slower square-root curve makes early growth modest while preserving
  // long-term progression. Ten canvas pixels represent one displayed metre.
  return 80 + 25 * math.sqrt(productiveSeconds / 60);
}

class _VineWorldPainter extends CustomPainter {
  _VineWorldPainter({required this.hours, required this.growth, required this.ownedItems, required this.cloudPhase, required this.animalLevel, required this.flowerLevel, required this.fruitLevel});
  final double hours;
  final double growth;
  final Set<String> ownedItems;
  final double cloudPhase;
  final int animalLevel;
  final int flowerLevel;
  final int fruitLevel;
  final Paint _paint = Paint()..isAntiAlias = true;

  static const _milestones = [0.0, 1.0, 4.0, 12.0, 30.0, 80.0, 160.0, 300.0, 600.0, 1000.0];
  static const _sky = [
    [Color(0xFF101A38), Color(0xFF263B65)],
    [Color(0xFF182443), Color(0xFF51466A)],
    [Color(0xFF493C68), Color(0xFFF3A06D)],
    [Color(0xFF72C8E8), Color(0xFFB8E9D1)],
    [Color(0xFF55A9D5), Color(0xFFB5E8F4)],
    [Color(0xFF276C9E), Color(0xFF173B70)],
    [Color(0xFF101A3D), Color(0xFF30245F)],
    [Color(0xFF171A43), Color(0xFF523A79)],
    [Color(0xFF171A43), Color(0xFF523A79)],
    [Color(0xFF201C50), Color(0xFF5D477F)],
  ];

  Color _mix(Color a, Color b, double t) =>
      Color.lerp(a, b, t.clamp(0.0, 1.0))!;

  void _oval(Canvas c, Rect r, Color color) {
    _paint
      ..shader = null
      ..color = color
      ..style = PaintingStyle.fill;
    c.drawOval(r, _paint);
  }

  void _drawLeaf(Canvas c, Offset base, double angle, double scale,
      {Color color = const Color(0xFF49A968)}) {
    c.save();
    c.translate(base.dx, base.dy);
    c.rotate(angle);
    final leaf = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(12 * scale, -22 * scale, 43 * scale, -17 * scale)
      ..quadraticBezierTo(39 * scale, 7 * scale, 0, 0)
      ..close();
    _paint
      ..shader = null
      ..color = const Color(0xFF286344)
      ..style = PaintingStyle.fill;
    c.drawPath(leaf.shift(const Offset(0, 3)), _paint);
    _paint.color = color;
    c.drawPath(leaf, _paint);
    _paint
      ..color = const Color(0x889DE28A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, 2.5 * scale);
    c.drawLine(Offset(4 * scale, -1 * scale),
        Offset(34 * scale, -13 * scale), _paint);
    _paint.style = PaintingStyle.fill;
    c.restore();
  }

  void _drawFlower(Canvas c, Offset center, double scale, int variant) {
    c.save();
    c.translate(center.dx, center.dy);
    final petal = flowerLevel >= 5 ? const Color(0xFFB7F1E4) : flowerLevel >= 4 ? const Color(0xFFFFD36E) : flowerLevel >= 3 ? const Color(0xFFC7A5F2) : flowerLevel >= 2 ? const Color(0xFF9DCBFF) : flowerLevel >= 1 ? const Color(0xFFFFB6D0) : variant.isEven ? const Color(0xFFFFE9F0) : const Color(0xFFFFDDA0);
    for (int p = 0; p < 5; p++) {
      final angle = p * math.pi * 2 / 5;
      c.save();
      c.rotate(angle);
      _oval(c, Rect.fromCenter(
        center: Offset(0, -7 * scale),
        width: 7 * scale, height: 11 * scale,
      ), petal);
      c.restore();
    }
    _oval(c, Rect.fromCircle(
      center: Offset.zero, radius: 3.6 * scale,
    ), const Color(0xFFFFC83D));
    c.restore();
  }

  void _drawFruit(Canvas c, Offset center, double scale, int kind) {
    final colors = [
      const Color(0xFFD94B43), // apple
      const Color(0xFFFFB36B), // peach
      const Color(0xFFE9C84C), // golden pear
      const Color(0xFF9D75D6), // star fruit / exotic fruit
    ];
    final baseColor = colors[kind.clamp(0, colors.length - 1)];
    final color = fruitLevel >= 5 ? const Color(0xFFB68BE8) : fruitLevel >= 4 ? const Color(0xFFFFD36E) : fruitLevel >= 3 ? const Color(0xFFFF8FCB) : fruitLevel >= 2 ? const Color(0xFF9DE8E0) : baseColor;
    c.save();
    c.translate(center.dx, center.dy);
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * scale
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF76513A);
    c.drawLine(Offset(0, -5 * scale), Offset(1 * scale, -11 * scale), _paint);
    _paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF64A957);
    final leaf = Path()
      ..moveTo(0, -8 * scale)
      ..quadraticBezierTo(8 * scale, -15 * scale, 10 * scale, -7 * scale)
      ..quadraticBezierTo(5 * scale, -3 * scale, 0, -8 * scale)
      ..close();
    c.drawPath(leaf, _paint);
    _oval(c, Rect.fromCenter(
      center: Offset.zero,
      width: (kind == 2 ? 13 : 15) * scale,
      height: (kind == 2 ? 19 : 15) * scale,
    ), color);
    _oval(c, Rect.fromCircle(
      center: Offset(-3 * scale, -3 * scale), radius: 2 * scale,
    ), const Color(0x66FFFFFF));
    if (fruitLevel >= 1 || ownedItems.contains('glowing_fruit')) {
      _oval(c, Rect.fromCircle(center: Offset.zero, radius: 12 * scale), const Color(0x33FFF4A8));
    }
    c.restore();
  }

  void _drawButterfly(Canvas c, Offset center, double scale, double flap) {
    c.save(); c.translate(center.dx, center.dy);
    final wing = (5 + 4 * math.sin(flap)).abs() * scale;
    _oval(c, Rect.fromCenter(center: Offset(-5 * scale, -2 * scale), width: wing * 1.5, height: 11 * scale), const Color(0xFFFFC86B));
    _oval(c, Rect.fromCenter(center: Offset(5 * scale, -2 * scale), width: wing * 1.5, height: 11 * scale), const Color(0xFFFF91BD));
    _paint..color = const Color(0xFF594536)..strokeWidth = 1.7 * scale..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    c.drawLine(Offset(0, -5 * scale), Offset(0, 6 * scale), _paint);
    c.drawLine(Offset(0, -4 * scale), Offset(-3 * scale, -8 * scale), _paint);
    c.drawLine(Offset(0, -4 * scale), Offset(3 * scale, -8 * scale), _paint);
    _paint.style = PaintingStyle.fill; c.restore();
  }

  void _drawBird(Canvas c, Offset center, double scale, double flap) {
    c.save(); c.translate(center.dx, center.dy);
    _paint..color = const Color(0xFF344E55)..style = PaintingStyle.stroke..strokeWidth = 3.2 * scale..strokeCap = StrokeCap.round;
    final lift = math.sin(flap) * 7 * scale;
    final wings = Path()..moveTo(-2 * scale, 0)..quadraticBezierTo(-13 * scale, -12 * scale - lift, -22 * scale, -5 * scale)..moveTo(2 * scale, 0)..quadraticBezierTo(13 * scale, -12 * scale - lift, 22 * scale, -5 * scale);
    c.drawPath(wings, _paint); _paint.style = PaintingStyle.fill;
    _oval(c, Rect.fromCenter(center: Offset.zero, width: 9 * scale, height: 7 * scale), const Color(0xFF5C7D76));
    c.drawCircle(Offset(4 * scale, -3 * scale), 1.2 * scale, _paint..color = const Color(0xFF182C2D));
    c.restore();
  }

  void _drawRabbit(Canvas c, Offset center, double scale, double hop) {
    c.save(); c.translate(center.dx, center.dy - hop.abs() * 9 * scale);
    _oval(c, Rect.fromCenter(center: Offset.zero, width: 25 * scale, height: 17 * scale), const Color(0xFFE7DED0));
    _oval(c, Rect.fromCenter(center: Offset(10 * scale, -8 * scale), width: 13 * scale, height: 13 * scale), const Color(0xFFF1E8DC));
    _oval(c, Rect.fromCenter(center: Offset(7 * scale, -19 * scale), width: 5 * scale, height: 17 * scale), const Color(0xFFE8C4C1));
    _oval(c, Rect.fromCenter(center: Offset(14 * scale, -18 * scale), width: 5 * scale, height: 16 * scale), const Color(0xFFE8C4C1));
    _oval(c, Rect.fromCircle(center: Offset(14 * scale, -9 * scale), radius: 1.5 * scale), const Color(0xFF433B38));
    _oval(c, Rect.fromCircle(center: Offset(-12 * scale, -2 * scale), radius: 5 * scale), Colors.white);
    c.restore();
  }

  void _drawSquirrel(Canvas c, Offset center, double scale, double sway) {
    c.save(); c.translate(center.dx, center.dy);
    _paint..color = const Color(0xFFB96F3F)..style = PaintingStyle.stroke..strokeWidth = 6 * scale..strokeCap = StrokeCap.round;
    final tail = Path()..moveTo(-5 * scale, 5 * scale)..cubicTo(-22 * scale, -5 * scale + sway, -18 * scale, -27 * scale + sway, -5 * scale, -23 * scale + sway);
    c.drawPath(tail, _paint); _paint.style = PaintingStyle.fill;
    _oval(c, Rect.fromCenter(center: Offset(1 * scale, 0), width: 16 * scale, height: 21 * scale), const Color(0xFFC9824D));
    _oval(c, Rect.fromCenter(center: Offset(5 * scale, -12 * scale), width: 12 * scale, height: 12 * scale), const Color(0xFFD99A60));
    _oval(c, Rect.fromCircle(center: Offset(8 * scale, -14 * scale), radius: 1.2 * scale), const Color(0xFF382B25));
    c.restore();
  }

  void _drawDeer(Canvas c, Offset center, double scale) {
    c.save(); c.translate(center.dx, center.dy);
    _oval(c, Rect.fromCenter(center: Offset.zero, width: 32 * scale, height: 18 * scale), const Color(0xFFB98254));
    _oval(c, Rect.fromCenter(center: Offset(15 * scale, -12 * scale), width: 11 * scale, height: 19 * scale), const Color(0xFFC99568));
    _paint..color = const Color(0xFF765039)..strokeWidth = 2 * scale..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    c.drawLine(Offset(14 * scale, -20 * scale), Offset(10 * scale, -31 * scale), _paint);
    c.drawLine(Offset(10 * scale, -31 * scale), Offset(5 * scale, -35 * scale), _paint);
    c.drawLine(Offset(10 * scale, -31 * scale), Offset(15 * scale, -36 * scale), _paint);
    c.drawLine(Offset(18 * scale, -20 * scale), Offset(22 * scale, -31 * scale), _paint);
    c.drawLine(Offset(22 * scale, -31 * scale), Offset(18 * scale, -36 * scale), _paint);
    c.drawLine(Offset(22 * scale, -31 * scale), Offset(27 * scale, -35 * scale), _paint);
    _paint.style = PaintingStyle.fill; c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rootY = h - 86.0;
    final tipY = rootY - growth;
    final heightMeters = (growth - 80).clamp(0.0, double.infinity) / 10;
    final stage = _milestones.lastIndexWhere((v) => hours >= v).clamp(0, _milestones.length - 2).toInt();
    final span = _milestones[stage + 1] - _milestones[stage];
    final blend = ((hours - _milestones[stage]) / span).clamp(0.0, 1.0);
    final top = _mix(_sky[stage][0], _sky[stage + 1][0], blend);
    final bottom = _mix(_sky[stage][1], _sky[stage + 1][1], blend);

    _paint.shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [top, _mix(top, bottom, .48), bottom],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, _paint);
    _paint.shader = null;

    final random = math.Random(781);
    // The sky continues behind the entire climb, not just a small island.
    if (hours < 4) {
      for (int i = 0; i < (h / 45).ceil().clamp(30, 500); i++) {
        final x = random.nextDouble() * w;
        final y = random.nextDouble() * h;
        final r = .8 + random.nextDouble() * 1.8;
        _oval(canvas, Rect.fromCircle(center: Offset(x, y), radius: r),
            Colors.white.withValues(alpha: .3 + random.nextDouble() * .55));
      }
    } else if (hours < 600) {
      _oval(canvas, Rect.fromLTWH(w * .70, tipY + 130, 130, 130),
          const Color(0x44FFF1C2));
      _oval(canvas, Rect.fromLTWH(w * .74, tipY + 150, 78, 78),
          const Color(0xFFFFE7A3));
    }

    // Decorative clouds drift independently of productive time and plant growth.
    int cloudIndex = 0;
    for (double y = tipY + 115; y < rootY - 35; y += 470) {
      final direction = cloudIndex.isEven ? 1.0 : -1.0;
      final travel = (cloudPhase * (cloudIndex.isEven ? 1.0 : .72) + cloudIndex * .37) % 1.0;
      final x = direction > 0
          ? -175 + travel * (w + 350)
          : w + 175 - travel * (w + 350);
      final opacity = hours < 4 ? .22 : .52;
      _oval(canvas, Rect.fromLTWH(x, y, 150, 35), Colors.white.withValues(alpha: opacity));
      _oval(canvas, Rect.fromLTWH(x + 32, y - 24, 88, 58), Colors.white.withValues(alpha: opacity + .08));
      _oval(canvas, Rect.fromLTWH(x + 84, y - 7, 96, 38), Colors.white.withValues(alpha: opacity));
      cloudIndex++;
    }

    if (hours >= 600) {
      // The moon becomes a distant landmark only after the climb reaches space.
      _oval(canvas, Rect.fromLTWH(w * .70, tipY + 250, 116, 116), const Color(0x667C91C8));
      _oval(canvas, Rect.fromLTWH(w * .72, tipY + 246, 108, 108), const Color(0xFFE3E7F2));
      _oval(canvas, Rect.fromLTWH(w * .75, tipY + 270, 18, 15), const Color(0xFFD0D5E5));
      _oval(canvas, Rect.fromLTWH(w * .78, tipY + 300, 24, 19), const Color(0xFFD0D5E5));
      for (int i = 0; i < (h / 36).ceil().clamp(30, 600); i++) {
        final x = random.nextDouble() * w;
        final y = random.nextDouble() * h;
        _oval(canvas, Rect.fromCircle(
          center: Offset(x, y), radius: .8 + random.nextDouble() * 1.7),
          Colors.white.withValues(alpha: .25 + random.nextDouble() * .6));
      }
      for (double y = tipY + 700; y < rootY; y += 1900) {
        final x = w * (.18 + (math.sin(y / 800) + 1) * .28);
        _oval(canvas, Rect.fromLTWH(x, y, 100, 100),
            const Color(0xFF6979C8));
        _oval(canvas, Rect.fromLTWH(x - 10, y - 10, 100, 100),
            const Color(0xFF9A8AD2));
      }
    }

    // Soft distant scenery gives scale to the climb.
    for (double y = tipY + 420; y < rootY; y += 1250) {
      final layer = Path()
        ..moveTo(0, y + 170)
        ..quadraticBezierTo(w * .22, y - 30, w * .48, y + 150)
        ..quadraticBezierTo(w * .76, y - 50, w, y + 130)
        ..lineTo(w, y + 260)
        ..lineTo(0, y + 260)
        ..close();
      _paint
        ..color = hours >= 8
            ? const Color(0x334B8D77)
            : const Color(0x223D456F)
        ..style = PaintingStyle.fill;
      canvas.drawPath(layer, _paint);
    }

    // Main stem: broad, shaded and organic, like a giant beanstalk.
    final stem = Path()..moveTo(w * .50, rootY);
    const sections = 34;
    for (int i = 1; i <= sections; i++) {
      final t0 = (i - 1) / sections;
      final t1 = i / sections;
      final y0 = rootY - growth * t0;
      final y1 = rootY - growth * t1;
      final x0 = w * .5 + math.sin(t0 * math.pi * 5.4) * w * .115;
      final x1 = w * .5 + math.sin(t1 * math.pi * 5.4) * w * .115;
      stem.cubicTo(
        x0 + math.cos(t0 * math.pi * 5.4) * w * .10, y0 - growth / sections * .32,
        x1 - math.cos(t1 * math.pi * 5.4) * w * .10, y1 + growth / sections * .32,
        x1, y1,
      );
    }
    // Layered stem shading: deep edge, living green body and a soft raised ridge.
    // The stem becomes broader and more richly coloured as the plant matures.
    final maturity = (hours / 80).clamp(0.0, 1.0);
    final stemWidth = 25.0 + maturity * 19.0;
    _paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF123F35)
      ..strokeWidth = stemWidth + 12;
    canvas.drawPath(stem, _paint);
    _paint
      ..color = _mix(const Color(0xFF28764C), const Color(0xFF276344), maturity)
      ..strokeWidth = stemWidth;
    canvas.drawPath(stem, _paint);
    _paint
      ..color = _mix(const Color(0xFF63B96B), const Color(0xFF4F9D5D), maturity)
      ..strokeWidth = stemWidth * .57;
    canvas.drawPath(stem, _paint);

    // A narrow off-centre highlight gives the stem a rounded, organic surface.
    final ridge = Path();
    for (int i = 0; i <= 80; i++) {
      final t = i / 80;
      final y = rootY - growth * t;
      final x = w * .5 + math.sin(t * math.pi * 5.4) * w * .115;
      final offset = math.sin(t * math.pi * 21) * 2.4;
      final point = Offset(x - stemWidth * .13 + offset, y);
      if (i == 0) {
        ridge.moveTo(point.dx, point.dy);
      } else {
        ridge.lineTo(point.dx, point.dy);
      }
    }
    _paint
      ..color = const Color(0x668FE08A)
      ..strokeWidth = math.max(2.5, stemWidth * .105)
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(ridge, _paint);

    // Fine longitudinal grooves and subtle growth nodes break up the smooth tube.
    final groove = Path();
    for (int i = 0; i <= 80; i++) {
      final t = i / 80;
      final y = rootY - growth * t;
      final x = w * .5 + math.sin(t * math.pi * 5.4) * w * .115;
      final offset = math.sin(t * math.pi * 21 + 1.2) * 2.0;
      final point = Offset(x + stemWidth * .20 + offset, y);
      if (i == 0) {
        groove.moveTo(point.dx, point.dy);
      } else {
        groove.lineTo(point.dx, point.dy);
      }
    }
    _paint
      ..color = const Color(0x44305C3E)
      ..strokeWidth = math.max(1.8, stemWidth * .07);
    canvas.drawPath(groove, _paint);

    // Small raised nodes appear at intervals along the vine, like real stem joints.
    final nodeCount = (growth / 185).floor().clamp(1, 120);
    for (int i = 1; i <= nodeCount; i++) {
      final t = i / (nodeCount + 1);
      final y = rootY - growth * t;
      final x = w * .5 + math.sin(t * math.pi * 5.4) * w * .115;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.cos(t * math.pi * 5.4) * .28);
      _paint
        ..color = const Color(0x55305C3E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2.0, stemWidth * .10);
      canvas.drawArc(
        Rect.fromCenter(center: Offset.zero, width: stemWidth * .78, height: 9),
        .12, math.pi - .24, false, _paint,
      );
      _paint
        ..color = const Color(0x448FE08A)
        ..strokeWidth = math.max(1.5, stemWidth * .055);
      canvas.drawArc(
        Rect.fromCenter(center: Offset(0, -2), width: stemWidth * .58, height: 5),
        .15, math.pi - .3, false, _paint,
      );
      canvas.restore();
    }
    _paint.style = PaintingStyle.fill;

    // Height markers: one discreet label every 200 metres.
    final markerCount = (heightMeters / 200).floor().clamp(0, 500);
    for (int marker = 1; marker <= markerCount; marker++) {
      final markerMeters = marker * 200;
      final markerY = rootY - markerMeters * 10;
      if (markerY < 12 || markerY > h - 12) continue;
      final vineX = w * .5 + math.sin((markerMeters * 10 / growth) * math.pi * 5.4) * w * .115;
      final side = vineX < w * .5 ? 1.0 : -1.0;
      _paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0x99FFFFFF);
      canvas.drawLine(Offset(vineX + side * 25, markerY), Offset(vineX + side * 54, markerY), _paint);
      _paint.style = PaintingStyle.fill;
      final label = TextPainter(
        text: TextSpan(text: '$markerMeters m', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, shadows: [Shadow(color: Color(0xAA102A31), blurRadius: 4)])),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelX = side > 0 ? vineX + 60 : vineX - 60 - label.width;
      label.paint(canvas, Offset(labelX, markerY - label.height / 2));
    }

    // Large side branches and paired leaves, spaced along the full plant.
    final branchCount = hours < 1
        ? 0
        : hours < 4
            ? 1
            : hours < 12
                ? 2
                : hours < 30
                    ? 5
                    : (math.sqrt(hours - 29) * 3).ceil().clamp(5, 220);
    for (int i = 0; i < branchCount; i++) {
      final t = (i + .5) / branchCount;
      final y = rootY - growth * t;
      final x = w * .5 + math.sin(t * math.pi * 5.4) * w * .115;
      final side = i.isEven ? -1.0 : 1.0;
      final reach = w * (.20 + .035 * math.sin(i * 2.1));
      final branch = Path()
        ..moveTo(x, y)
        ..quadraticBezierTo(x + side * reach * .55, y - 18,
            x + side * reach, y - 65);
      _paint
        ..color = const Color(0xFF286344)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(branch, _paint);
      _paint
        ..color = const Color(0xFF58A968)
        ..strokeWidth = 9;
      canvas.drawPath(branch, _paint);
      _paint.style = PaintingStyle.fill;
      _drawLeaf(canvas, Offset(x + side * reach * .40, y - 20),
          side * -.55, 1.05 + (i % 3) * .18,
          color: i % 4 == 0
              ? const Color(0xFF85CE72)
              : const Color(0xFF49A968));
      _drawLeaf(canvas, Offset(x + side * reach * .82, y - 58),
          side * -.12, 1.15 + (i % 2) * .18,
          color: const Color(0xFF63B96C));
      if (i % 5 == 2) {
        _drawLeaf(canvas, Offset(x - side * 8, y - 5),
            -side * 2.1, .92, color: const Color(0xFF9BD77C));
      }
      // Blossoms arrive first and spread gradually through the older branches.
      if (hours >= 80 && i % 4 == 1) {
        _drawFlower(canvas,
            Offset(x + side * reach * .96, y - 83),
            hours >= 160 ? 1.0 : .78, i);
      }

      // Fruits appear in successive families, never all at the same time.
      // A few branches bear each new fruit type while flowers remain elsewhere.
      if (hours >= 160 && i % 7 == 3) {
        _drawFruit(canvas, Offset(x + side * reach * .98, y - 87), .88, 0);
      }
      if (hours >= 300 && i % 11 == 5) {
        _drawFruit(canvas, Offset(x + side * reach * .98, y - 88), .94, 1);
      }
      if (hours >= 500 && i % 13 == 7) {
        _drawFruit(canvas, Offset(x + side * reach * .98, y - 88), 1.0, 2);
      }
      if (hours >= 800 && i % 17 == 9) {
        _drawFruit(canvas, Offset(x + side * reach * .98, y - 89), 1.04, 3);
      }
    }

    // Purchased plant cosmetics are displayed beside the growing tip as a living preview,
    // even before the natural stage unlocks them farther down the vine.
    if (hours < 80 && (ownedItems.contains('pink_blossoms') || ownedItems.contains('blue_blossoms'))) {
      _drawFlower(canvas, Offset(w * .56, tipY + 18), 1.15, 0);
    }
    if (hours < 160 && ownedItems.contains('glowing_fruit')) {
      _drawFruit(canvas, Offset(w * .43, tipY + 26), 1.0, 0);
    }

    // Purchased butterflies can be previewed at the current growing tip too,
    // so early purchases never feel invisible while the garden matures.

    // Wildlife has its own slow, looping behaviour; it is purely decorative.
    if (animalLevel >= 1) {
      for (int i = 0; i < 2; i++) {
        final phase = (cloudPhase * 2.0 + i * .48) % 1.0;
        if (phase > .12 && phase < .88) {
          final t = (phase - .12) / .76;
          final x = w * (.08 + .84 * t);
          final y = rootY - growth * (.48 + .12 * math.sin(t * math.pi * 2 + i)) + 12 * math.sin(t * math.pi * 4);
          _drawButterfly(canvas, Offset(x, y), .82, cloudPhase * math.pi * 18 + i);
        }
      }
    }
    if (animalLevel >= 2) {
      for (int i = 0; i < 2; i++) {
        final phase = (cloudPhase * .72 + i * .57) % 1.0;
        final x = w * (.12 + .76 * phase);
        final y = rootY - growth * (.70 + .08 * math.sin(phase * math.pi * 2 + i));
        _drawBird(canvas, Offset(x, y), .9, cloudPhase * math.pi * 5 + i);
      }
    }
    if (animalLevel >= 3 && growth > 110) {
      final baseY = rootY - math.min(growth * .28, 100);
      _drawRabbit(canvas, Offset(w * .24, baseY), .9, math.sin(cloudPhase * math.pi * 4));
      _drawSquirrel(canvas, Offset(w * .76, baseY - 48), .9, math.sin(cloudPhase * math.pi * 2));
    }
    if (animalLevel >= 4 && growth > 180) {
      final y = rootY - math.min(growth * .55, 210);
      _drawSquirrel(canvas, Offset(w * .18, y), 1.0, math.sin(cloudPhase * math.pi * 2.4));
      _drawDeer(canvas, Offset(w * .78, y + 36), .85);
    }
    if (animalLevel >= 5 && growth > 240) {
      final y = rootY - math.min(growth * .78, 310);
      _drawDeer(canvas, Offset(w * .28, y), 1.0);
      _drawRabbit(canvas, Offset(w * .68, y + 35), 1.05, math.sin(cloudPhase * math.pi * 3));
    }

    // Small settlements and treetops appear much later along the giant vine.
    if (hours >= 300) {
      final places = ((hours - 299) / 120).floor().clamp(1, 80);
      for (int i = 0; i < places; i++) {
        final t = (i + 1) / (places + 1);
        final y = rootY - growth * t;
        final x = w * (i.isEven ? .16 : .76);
        _paint.color = const Color(0xFF76523C);
        canvas.drawRect(Rect.fromLTWH(x + 12, y - 28, 9, 30), _paint);
        _oval(canvas, Rect.fromLTWH(x - 4, y - 62, 42, 43),
            const Color(0xFF3E965E));
        if (i % 2 == 1) {
          final house = Path()
            ..moveTo(x - 5, y - 23)
            ..lineTo(x + 16, y - 49)
            ..lineTo(x + 39, y - 23)
            ..close();
          _paint.color = const Color(0xFFB95E50);
          canvas.drawPath(house, _paint);
          _paint.color = const Color(0xFFFFDDA9);
          canvas.drawRect(Rect.fromLTWH(x + 1, y - 23, 30, 21), _paint);
          _paint.color = const Color(0xFF76523C);
          canvas.drawRect(Rect.fromLTWH(x + 12, y - 15, 8, 13), _paint);
        }
      }
    }

    // Root mound and the first seed remain at the very bottom.
    final mound = Path()
      ..moveTo(0, rootY + 12)
      ..quadraticBezierTo(w * .5, rootY - 72, w, rootY + 12)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    _paint.color = const Color(0xFF5A493D);
    canvas.drawPath(mound, _paint);
    final grass = Path()
      ..moveTo(0, rootY + 12)
      ..quadraticBezierTo(w * .5, rootY - 72, w, rootY + 12)
      ..lineTo(w, rootY + 48)
      ..quadraticBezierTo(w * .5, rootY - 34, 0, rootY + 48)
      ..close();
    _paint.color = const Color(0xFF72A95D);
    canvas.drawPath(grass, _paint);
    _oval(canvas, Rect.fromLTWH(w * .5 - 20, rootY - 22, 40, 38),
        const Color(0xFF9B7046));
    _oval(canvas, Rect.fromLTWH(w * .5 - 12, rootY - 19, 24, 24),
        const Color(0xFFD8B078));
  }

  @override
  bool shouldRepaint(covariant _VineWorldPainter old) =>
      old.hours != hours || old.growth != growth || old.cloudPhase != cloudPhase || old.animalLevel != animalLevel || old.flowerLevel != flowerLevel || old.fruitLevel != fruitLevel || !setEquals(old.ownedItems, ownedItems);
}
