import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'dart:ui';

final readTouch = DynamicLibrary.process()
    .lookupFunction<Int32 Function(), int Function()>('next_touch');
final syncTouch = DynamicLibrary.process()
    .lookupFunction<Void Function(), void Function()>('sync_touch');
const tabs = ['总览', 'CPU', '内存', '磁盘'];
const accents = [mint, mint, blue, amber];
int page = 0, selected = 1;
final readKey = DynamicLibrary.process()
    .lookupFunction<Int32 Function(), int Function()>('next_key');

void keyPress(int code) {
  switch (code) {
    case 105:
      selectPage(page - 1); // KEY_LEFT
    case 106:
      selectPage(page + 1); // KEY_RIGHT
    case 103: // KEY_UP
    case 108: // KEY_DOWN
      final step = code == 103 ? -1 : 1;
      selected = 1 + (selected - 1 + step) % 3;
      selectPage(page == 0 ? 0 : selected);
    case 28:
      selectPage(page == 0 ? selected : 0); // KEY_ENTER
    case 1:
      selectPage(0); // KEY_ESC
  }
}

Offset? start;
void selectPage(int n) {
  page = n % tabs.length;
  if (page != 0) selected = page;
  PlatformDispatcher.instance.scheduleFrame();
}

void input(Timer timer) {
  for (int key = readKey(); key != 0; key = readKey()) {
    keyPress(key);
  }
  for (int event = readTouch(); event != 0; event = readTouch()) {
    if (event >> 24 == 3) {
      start = null; // Wake only, discard the matching release.
      continue;
    }
    final point = Offset(
      ((event >> 12) & 4095).toDouble(),
      (event & 4095).toDouble(),
    );
    if (event >> 24 == 1) {
      start = point;
      continue;
    }
    final from = start;
    start = null;
    if (from == null) continue;
    final d = point - from;
    if (d.dx.abs() > 75 && d.dx.abs() > d.dy.abs() * 1.4) {
      selectPage(page + (d.dx < 0 ? 1 : -1));
    } else if (d.distance < 35) {
      if (point.dy >= 1152) {
        selectPage((point.dx ~/ 180).clamp(0, 3));
      } else if (page == 0 && point.dy >= 138) {
        selectPage(
          point.dy < 564
              ? 1
              : point.dy < 788
              ? 2
              : 3,
        );
      }
    }
  }
}

final memoryHistory = <double>[];
final details = <String, int>{};

final disk = DynamicLibrary.process()
    .lookupFunction<Int64 Function(Int32, Int32), int Function(int, int)>(
      'disk_bytes',
    );
final history = <double>[];
final usage = <double>[];
final previous = <String, (int, int)>{};
int total = 0, used = 0;
String temperature = '—';

void sample() {
  syncTouch();
  usage.clear();
  for (final row in File(
    '/proc/stat',
  ).readAsLinesSync().where((s) => s.startsWith('cpu'))) {
    final parts = row.split(RegExp(r'\s+'));
    final v = parts.skip(1).take(8).map(int.parse).toList();
    final sum = v.reduce((a, b) => a + b), idle = v[3] + v[4];
    final old = previous[parts.first];
    previous[parts.first] = (sum, idle);
    usage.add(
      old == null || old.$1 == sum
          ? 0
          : (1 - (idle - old.$2) / (sum - old.$1)).clamp(0.0, 1.0),
    );
  }
  if (history.length == 60) history.removeAt(0);
  history.add(usage.first);
  final mem = File('/proc/meminfo').readAsStringSync();
  int mib(String key) =>
      int.parse(RegExp('$key: +([0-9]+)').firstMatch(mem)![1]!) ~/ 1024;
  total = mib('MemTotal');
  used = total - mib('MemAvailable');
  if (memoryHistory.length == 60) memoryHistory.removeAt(0);
  memoryHistory.add(used / total);
  details.addAll({
    '可用内存': total - used,
    '空闲内存': mib('MemFree'),
    '文件缓存': mib('Cached'),
    '缓冲区': mib('Buffers'),
    '内核对象缓存': mib('Slab'),
    '交换空间总量': mib('SwapTotal'),
  });
  try {
    temperature =
        '${(int.parse(File('/sys/class/thermal/thermal_zone0/temp').readAsStringSync().trim()) / 1000).toStringAsFixed(1)} °C';
  } on IOException {
    temperature = '—';
  }
  PlatformDispatcher.instance.scheduleFrame();
}

const white = 0xffeff6ff,
    muted = 0xffa1b2c7,
    mint = 0xff52e3ba,
    blue = 0xff80acff,
    amber = 0xffffbf73,
    panel = 0xff162335,
    track = 0xff29394e;
String pct(double n) => '${(n * 100).toStringAsFixed(1)}%';
void draw(Duration time) {
  final view = PlatformDispatcher.instance.views.first;
  final rec = PictureRecorder(), c = Canvas(rec);
  c.scale(view.physicalSize.width / 720, view.physicalSize.height / 1280);
  c.drawColor(const Color(0xff0b1320), BlendMode.src);
  void box(
    double x,
    double y,
    double w,
    double h,
    int color, [
    double radius = 8,
  ]) {
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        Radius.circular(radius),
      ),
      Paint()..color = Color(color),
    );
  }

  void label(
    String s,
    double x,
    double y,
    double size, [
    int color = white,
    bool right = false,
  ]) {
    final p =
        (ParagraphBuilder(
                ParagraphStyle(fontFamily: 'Han', fontSize: size, height: 1.15),
              )
              ..pushStyle(TextStyle(color: Color(color)))
              ..addText(s))
            .build()
          ..layout(const ParagraphConstraints(width: 700));
    c.drawParagraph(p, Offset(right ? x - p.maxIntrinsicWidth : x, y));
    p.dispose();
  }

  void bar(double x, double y, double width, double f, int color) {
    box(x, y, width, 12, track);
    if (f > 0) box(x, y, width * f, 12, color);
  }

  label(['系统监控', '处理器', '内存', '磁盘空间'][page], 36, 33, 42);
  box(535, 55, 14, 14, mint);
  label(DateTime.now().toString().substring(11, 19), 684, 43, 28, mint, true);
  label('RV1126B    /    ARM64', 38, 100, 23, muted);
  label(page == 0 ? '上下选择   确认进入' : '左右切页   返回总览', 682, 100, 22, muted, true);
  if (page == 0) {
    c.save();
    c.scale(1, 0.9);
    box(30, 158, 660, 460, panel, 28);
    label('CPU 占用率', 62, 186, 29);
    label('芯片温度   $temperature', 658, 191, 23, muted, true);
    label(pct(usage.first), 58, 226, 68, mint);
    for (int i = 0; i <= 4; i++) box(62, 338 + i * 34, 596, 1, track);
    final path = Path();
    for (int i = 0; i < history.length; i++) {
      final x = 658 - 596 * (history.length - 1 - i) / 59,
          y = 474 - 136 * history[i];
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(mint),
    );
    c.drawCircle(
      Offset(658, 474 - 136 * usage.first),
      6,
      Paint()..color = const Color(mint),
    );
    label('60 秒前', 62, 482, 19, muted);
    label('现在', 658, 482, 19, muted, true);
    for (int i = 0; i < 4 && i + 1 < usage.length; i++) {
      final x = 62.0 + i * 154;
      label('核$i', x, 538, 20, muted);
      label(pct(usage[i + 1]), x + 132, 535, 23, white, true);
      bar(x, 577, 132, usage[i + 1], mint);
    }
    box(30, 642, 660, 222, panel, 28);
    label('内存占用率', 62, 671, 29);
    label(pct(used / total), 658, 663, 39, blue, true);
    bar(62, 745, 596, used / total, blue);
    label('已用  $used MiB', 62, 788, 25);
    label('共  $total MiB', 658, 788, 25, muted, true);
    box(30, 888, 660, 360, panel, 28);
    label('磁盘空间', 62, 914, 29);
    for (int i = 0; i < 2; i++) {
      final y = 981.0 + i * 128;
      final cap = disk(i, 0), taken = disk(i, 1);
      label(i == 0 ? '系统分区   /' : '数据分区   /userdata', 62, y, 25);
      if (cap <= 0 || taken < 0) {
        label('不可用', 658, y, 24, muted, true);
        continue;
      }
      label(pct(taken / cap), 658, y - 6, 31, amber, true);
      bar(62, y + 49, 596, taken / cap, amber);
      final unit = i == 0 ? 'MiB' : 'GiB',
          scale = i == 0 ? 1048576 : 1073741824;
      String fmt(int n) => (n / scale).toStringAsFixed(i == 0 ? 0 : 2);
      label('已用  ${fmt(taken)}  /  ${fmt(cap)} $unit', 62, y + 72, 21, muted);
    }
    final (top, height) = [
      (158.0, 460.0),
      (642.0, 222.0),
      (888.0, 360.0),
    ][selected - 1];
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(30, top, 660, height),
        const Radius.circular(28),
      ),
      Paint()
        ..color = Color(accents[selected])
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    c.restore();
  } else if (page == 1 || page == 2) {
    final cpu = page == 1, color = accents[page];
    final values = cpu ? history : memoryHistory;
    box(30, 154, 660, 413, panel, 28);
    label(cpu ? '总占用率' : '内存占用率', 62, 184, 28);
    label(pct(values.last), 58, 226, 66, color);
    label(cpu ? temperature : '$used / $total MiB', 658, 252, 28, white, true);
    for (int i = 0; i <= 4; i++) box(62, 330 + i * 42, 596, 1, track);
    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final x = 658 - 596 * (values.length - 1 - i) / 59,
          y = 498 - 168 * values[i];
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Color(color),
    );
    c.drawCircle(
      Offset(658, 498 - 168 * values.last),
      6,
      Paint()..color = Color(color),
    );
    label('60 秒前', 62, 510, 20, muted);
    label('现在', 658, 510, 20, muted, true);
    box(30, 590, 660, 530, panel, 28);
    label(cpu ? '核心占用率' : '内存明细', 62, 619, 30);
    if (cpu) {
      for (int i = 1; i < usage.length && i <= 4; i++) {
        final y = 598.0 + i * 85;
        label('CPU ${i - 1}', 62, y, 25);
        label(pct(usage[i]), 658, y, 26, mint, true);
        bar(62, y + 43, 596, usage[i], mint);
      }
      final load = File(
        '/proc/loadavg',
      ).readAsStringSync().split(' ').take(3).join('   ');
      label('负载均值  1 / 5 / 15 分钟', 62, 1044, 22, muted);
      label(load, 658, 1040, 26, white, true);
    } else {
      int i = 0;
      for (final entry in details.entries) {
        final y = 688.0 + 67 * i++;
        label(entry.key, 62, y, 26, muted);
        label('${entry.value} MiB', 658, y, 27, white, true);
        if (i < details.length) box(62, y + 50, 596, 1, track);
      }
    }
  } else {
    for (int i = 0; i < 2; i++) {
      final y = 154.0 + i * 495;
      box(30, y, 660, 468, panel, 28);
      label(i == 0 ? '系统分区' : '数据分区', 62, y + 32, 30);
      label(i == 0 ? '/' : '/userdata', 658, y + 33, 26, muted, true);
      final cap = disk(i, 0), taken = disk(i, 1), avail = disk(i, 2);
      if (cap <= 0 || taken < 0 || avail < 0) {
        label('不可用', 62, y + 100, 30);
        continue;
      }
      label(pct(taken / cap), 58, y + 85, 62, amber);
      bar(62, y + 185, 596, taken / cap, amber);
      int j = 0;
      for (final row in {'总容量': cap, '已用空间': taken, '普通用户可用': avail}.entries) {
        final top = y + 236 + 70 * j++;
        label(row.key, 62, top, 26, muted);
        label(
          '${(row.value / 1048576).toStringAsFixed(1)} MiB',
          658,
          top,
          27,
          white,
          true,
        );
      }
    }
  }
  box(0, 1152, 720, 128, panel, 0);
  for (int i = 0; i < 4; i++) {
    final x = 180.0 * i;
    if (page == i) {
      box(x + 12, 1168, 156, 94, track, 22);
      box(x + 64, 1152, 52, 6, accents[i]);
    }
    label(tabs[i], x + 60, 1196, 29, page == i ? accents[i] : muted);
  }

  final picture = rec.endRecording();
  final scene = (SceneBuilder()..addPicture(Offset.zero, picture)).build();
  view.render(scene);
  scene.dispose();
  picture.dispose();
}

Future<void> main() async {
  final bytes = File(
    '/usr/share/fonts/source-han-sans-cn/SourceHanSansCN-Medium.otf',
  ).readAsBytesSync();
  await loadFontFromList(bytes, fontFamily: 'Han');
  sample();
  history.clear();
  memoryHistory.clear();
  await Future<void>.delayed(const Duration(milliseconds: 350));
  PlatformDispatcher.instance.onBeginFrame = draw;
  sample();
  Timer.periodic(const Duration(milliseconds: 32), input);
  ProcessSignal.sigusr1.watch().listen((_) {
    selectPage(page + 1);
  });
  ProcessSignal.sigusr2.watch().listen((_) {
    selectPage(page - 1);
  });
  Timer.periodic(const Duration(seconds: 1), (_) => sample());
}

