part of '../services.dart';

class _Physics extends StatelessWidget {
  const _Physics();

  @override
  Widget build(BuildContext context) => _column([
    _entry(
      context,
      Icons.science_outlined,
      '物理实验中心',
      () => _show(context, '物理实验中心', const _Experiments()),
    ),
    _gap,
    _entry(
      context,
      Icons.calculate_outlined,
      '物理实验计算器',
      () => _show(context, '物理实验计算器', const _Calculators()),
    ),
  ]);
}

class _Experiments extends StatefulWidget {
  const _Experiments();

  @override
  State<_Experiments> createState() => _ExperimentsState();
}

class _ExperimentsState extends State<_Experiments> {
  var section = 0;
  static const labs = [
    ('牛顿环测球面曲率半径', '11 月 5 日', '读数显微镜、牛顿环仪、钠光灯', 0),
    ('声速测量', '11 月 19 日', '声速测定仪、示波器、信号发生器', 0),
    ('单臂电桥法测电阻', '12 月 3 日', '电桥、检流计、电阻箱', 0),
    ('霍尔效应测磁场', '10 月 22 日', '霍尔元件、励磁线圈、数字电压表', 92),
    ('固体密度的测量', '10 月 8 日', '天平、量筒、游标卡尺', 96),
    ('静电场的描绘', '9 月 24 日', '导电纸、探针、直流电压表', 90),
  ];

  @override
  Widget build(BuildContext context) => _column([
    _segments(
      context,
      const ['实验安排', '实验成绩'],
      section,
      (i) => setState(() => section = i),
    ),
    for (final (name, day, instruments, score) in labs)
      if ((score == 0) == (section == 0)) ...[
        _gap,
        _entry(
          context,
          Icons.science_outlined,
          name,
          () {
            final formula = _formulas.singleWhere((item) => item.name == name);
            _show(
              context,
              name,
              Builder(
                builder: (context) => _column([
                  _fields(context, {
                    '实验时间': '$day 13:30–15:05',
                    '实验地点': '澄光楼 203',
                    '组别': '第 3 组',
                    '指导教师': '方老师',
                    '仪器': instruments,
                    if (score > 0) '实验成绩': '$score 分',
                  }),
                  _gap,
                  _action(context, '打开计算器', () => _calculate(context, formula)),
                ]),
              ),
            );
          },
          detail: score == 0 ? '$day 13:30–15:05 · 澄光楼 203' : '$day · $score 分',
        ),
      ],
  ]);
}

class _Formula {
  const _Formula(
    this.name,
    this.output,
    this.equation,
    this.unit,
    this.inputs,
    this.compute,
  );

  final String name, output, equation, unit;
  final Map<String, num> inputs;
  final double Function(List<double>) compute;
}

final _formulas = [
  _Formula(
    '牛顿环测球面曲率半径',
    '曲率半径',
    'R = (D1² − D2²) / (4Δmλ)',
    'm',
    {
      '外环直径 D1 (mm)': 7.32,
      '内环直径 D2 (mm)': 4.88,
      '环序差 Δm': 10,
      '波长 λ (nm)': 589.3,
    },
    (x) => 1000 * (x[0] * x[0] - x[1] * x[1]) / (4 * x[2] * x[3]),
  ),
  _Formula(
    '电子比荷的测量',
    '电子比荷',
    'e/m = 2U / (B²r²)',
    'C/kg',
    {'加速电压 U (V)': 180, '磁感应强度 B (mT)': 1.2, '轨道半径 r (cm)': 3.8},
    (x) => 2e10 * x[0] / (x[1] * x[1] * x[2] * x[2]),
  ),
  _Formula('灵敏电流计特性的研究', '电流常量', 'C = I / n', 'μA/格', {
    '电流 I (μA)': 2.4,
    '偏转格数 n': 30,
  }, (x) => x[0] / x[1]),
  _Formula('静电场的描绘', '平均电场强度', 'E = ΔU / Δd', 'V/m', {
    '电势差 ΔU (V)': 2,
    '等势线间距 Δd (cm)': 1.6,
  }, (x) => x[0] * 100 / x[1]),
  _Formula('电学元件伏安特性的研究', '电阻', 'R = U / I', 'Ω', {
    '电压 U (V)': 3,
    '电流 I (mA)': 24,
  }, (x) => x[0] * 1000 / x[1]),
  _Formula(
    '拉伸法测定金属丝的杨氏模量',
    '杨氏模量',
    'Y = 4FL / (πd²ΔL)',
    'GPa',
    {'拉力 F (N)': 30, '原长 L (m)': 1, '直径 d (mm)': .5, '伸长量 ΔL (mm)': .76},
    (x) => 4 * x[0] * x[1] / (math.pi * x[2] * x[2] * x[3]),
  ),
  _Formula('电位差计的原理和使用', '待测电动势', 'E = E0 L / L0', 'V', {
    '标准电动势 E0 (V)': 1.018,
    '待测平衡长度 L (cm)': 65,
    '标准平衡长度 L0 (cm)': 50,
  }, (x) => x[0] * x[1] / x[2]),
  _Formula('声速测量', '声速', 'v = 2fΔx', 'm/s', {
    '频率 f (Hz)': 40000,
    '相邻波节间距 Δx (mm)': 4.29,
  }, (x) => 2 * x[0] * x[1] / 1000),
  _Formula(
    '液体折射率的测量',
    '折射率',
    'n = sin((A + δ) / 2) / sin(A / 2)',
    '',
    {'棱镜顶角 A (°)': 60, '最小偏向角 δ (°)': 23.6},
    (x) => x[0] + x[1] >= 180
        ? double.nan
        : math.sin((x[0] + x[1]) * math.pi / 360) /
              math.sin(x[0] * math.pi / 360),
  ),
  _Formula('固体密度的测量', '固体密度', 'ρ = m / V', 'g/cm³', {
    '质量 m (g)': 54,
    '排水体积 V (mL)': 20,
  }, (x) => x[0] / x[1]),
  _Formula('单臂电桥法测电阻', '待测电阻', 'R = R0 R1 / R2', 'Ω', {
    '标准电阻 R0 (Ω)': 152,
    '比率臂 R1 (Ω)': 100,
    '比率臂 R2 (Ω)': 1000,
  }, (x) => x[0] * x[1] / x[2]),
  _Formula('霍尔效应测磁场', '磁感应强度', 'B = UH / (KH I)', 'T', {
    '霍尔电压 (mV)': 8.2,
    '霍尔灵敏度 V/(A·T)': 100,
    '工作电流 I (mA)': 5,
  }, (x) => x[0] / (x[1] * x[2])),
  _Formula('弗兰克-赫兹实验', '第一激发电压', 'ΔU = (U2 − U1) / N', 'V', {
    '前峰电压 U1 (V)': 6,
    '后峰电压 U2 (V)': 25.6,
    '峰间隔数 N': 4,
  }, (x) => (x[1] - x[0]) / x[2]),
  _Formula('光电效应测普朗克常量', '普朗克常量', 'h = eΔU / Δν', 'J·s', {
    '截止电压差 ΔU (V)': .828,
    '频率差 Δν (THz)': 200,
  }, (x) => 1.602176634e-31 * x[0] / x[1]),
  _Formula(
    '密立根油滴实验',
    '平衡油滴电荷量',
    'q = 4πr³ρgd / (3U)',
    'C',
    {'半径 r (μm)': 1, '有效密度 ρ (kg/m³)': 880, '板间距 d (mm)': 5, '平衡电压 U (V)': 374},
    (x) =>
        4 *
        math.pi *
        math.pow(x[0], 3) *
        x[1] *
        9.80665 *
        x[2] *
        1e-21 /
        (3 * x[3]),
  ),
  _Formula('金属电子逸出功', '逸出功', 'W = hc / λ0', 'eV', {
    '红限波长 λ0 (nm)': 540,
  }, (x) => 1239.841984 / x[0]),
  _Formula('刚体转动惯量的研究', '转动惯量', 'J = M / α', 'kg·m²', {
    '合力矩 M (N·m)': .02,
    '角加速度 α (rad/s²)': 1.6,
  }, (x) => x[0] / x[1]),
  _Formula('欧姆表的制作', '外接电阻', 'R = U / I − R0', 'Ω', {
    '电源电压 U (V)': 1.5,
    '读数 I (mA)': .5,
    '内阻 R0 (Ω)': 1500,
  }, (x) => x[0] * 1000 / x[1] - x[2]),
  _Formula(
    '漆包线电阻率的测定',
    '电阻率',
    'ρ = πd²R / (4L)',
    'Ω·m',
    {'直径 d (mm)': .25, '电阻 R (Ω)': .7, '长度 L (m)': 2},
    (x) => math.pi * x[0] * x[0] * x[1] * 1e-6 / (4 * x[2]),
  ),
  _Formula(
    '滑线变阻器特性的研究',
    '接入电阻',
    'R = R0 x / L',
    'Ω',
    {'总电阻 R0 (Ω)': 200, '接入长度 x (cm)': 12, '总长度 L (cm)': 30},
    (x) => x[1] > x[2] ? double.nan : x[0] * x[1] / x[2],
  ),
];

void _calculate(BuildContext context, _Formula formula) =>
    _show(context, formula.name, _FormulaInput(formula));

class _Calculators extends StatefulWidget {
  const _Calculators();

  @override
  State<_Calculators> createState() => _CalculatorsState();
}

class _CalculatorsState extends State<_Calculators> {
  var query = '';

  @override
  Widget build(BuildContext context) {
    final results = _formulas.where(
      (f) => '${f.name}${f.output}'.contains(query),
    );
    return _column([
      _Search('搜索计算器', (value) => setState(() => query = value)),
      _gap,
      if (results.isEmpty)
        _empty(context, '没有找到“$query”，试试实验名称')
      else
        _grid(
          [
            for (final formula in results)
              _entry(
                context,
                Icons.calculate_outlined,
                formula.name,
                () => _calculate(context, formula),
              ),
          ],
          minWidth: 285,
          maxColumns: 2,
        ),
    ]);
  }
}

class _FormulaInput extends StatefulWidget {
  const _FormulaInput(this.formula);
  final _Formula formula;

  @override
  State<_FormulaInput> createState() => _FormulaInputState();
}

class _FormulaInputState extends State<_FormulaInput> {
  late final inputs = [
    for (final value in widget.formula.inputs.values)
      TextEditingController(text: value.toString()),
  ];
  String? error;
  String? result;

  @override
  void dispose() {
    for (final input in inputs) {
      input.dispose();
    }
    super.dispose();
  }

  void _compute() {
    final values = [
      for (final field in inputs)
        double.tryParse(field.text.trim()) ?? double.nan,
    ];
    final invalid = values.indexWhere((value) => !value.isFinite || value <= 0);
    setState(() {
      result = null;
      if (invalid >= 0) {
        error = '请在“${widget.formula.inputs.keys.elementAt(invalid)}”中输入正数';
        return;
      }
      final answer = widget.formula.compute(values);
      if (!answer.isFinite || answer <= 0) {
        error = '请核对各项读数的大小关系和单位';
        return;
      }
      error = null;
      final display = answer < .001 || answer >= 1e6
          ? answer.toStringAsExponential(5)
          : double.parse(answer.toStringAsPrecision(6)).toString();
      result = '${widget.formula.output}　$display ${widget.formula.unit}'
          .trim();
    });
  }

  @override
  Widget build(BuildContext context) {
    final formula = widget.formula;
    return _column([
      Text(formula.equation, style: _bold.copyWith(color: context.accent)),
      const SizedBox(height: 18),
      for (final (index, label) in formula.inputs.keys.indexed) ...[
        Text(label, style: _secondary(context)),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: TextField(
            controller: inputs[index],
            decoration: _decoration(context, null),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {
              result = null;
              error = null;
            }),
            onSubmitted: (_) => _compute(),
          ),
        ),
        _gap,
      ],
      _bar([
        _action(context, '计算', _compute),
        _action(
          context,
          '重置',
          () => setState(() {
            for (final (i, value) in formula.inputs.values.indexed) {
              inputs[i].text = value.toString();
            }
            result = null;
            error = null;
          }),
        ),
      ]),
      if (error != null || result != null) ...[
        _gap,
        Semantics(
          liveRegion: true,
          child: Text(
            result ?? error!,
            style: _bold.copyWith(
              color: error == null
                  ? context.accent
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ),
      ],
    ]);
  }
}
