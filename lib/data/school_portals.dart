import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SchoolPortal {
  const SchoolPortal({
    required this.id,
    required this.name,
    required this.url,
    this.aliases = const [],
    this.region = '',
    this.systemHint = '',
    this.tip = '',
    this.recommendedSchedulePresetId,
    this.isCustom = false,
  });

  final String id;
  final String name;
  final String url;
  final List<String> aliases;
  final String region;
  final String systemHint;
  final String tip;
  final String? recommendedSchedulePresetId;
  final bool isCustom;

  String get hostLabel {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isNotEmpty ? host : url;
  }

  bool matches(String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (name.toLowerCase().contains(q)) return true;
    if (region.toLowerCase().contains(q)) return true;
    if (systemHint.toLowerCase().contains(q)) return true;
    if (url.toLowerCase().contains(q)) return true;
    for (final alias in aliases) {
      if (alias.toLowerCase().contains(q)) return true;
    }
    return false;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'aliases': aliases,
        'region': region,
        'systemHint': systemHint,
        'tip': tip,
        if (recommendedSchedulePresetId != null)
          'recommendedSchedulePresetId': recommendedSchedulePresetId,
        'isCustom': isCustom,
      };

  factory SchoolPortal.fromJson(Map<String, dynamic> json) {
    final rawAliases = json['aliases'];
    final aliases = rawAliases is List
        ? rawAliases.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final rawPreset = (json['recommendedSchedulePresetId'] as String?)?.trim();
    return SchoolPortal(
      id: (json['id'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
      url: (json['url'] as String? ?? '').trim(),
      aliases: aliases,
      region: (json['region'] as String? ?? '').trim(),
      systemHint: (json['systemHint'] as String? ?? '').trim(),
      tip: (json['tip'] as String? ?? '').trim(),
      recommendedSchedulePresetId:
          (rawPreset != null && rawPreset.isNotEmpty) ? rawPreset : null,
      isCustom: json['isCustom'] == true,
    );
  }
}

class SchoolPortalRegistry {
  SchoolPortalRegistry._();

  static const String defaultTip =
      '登录后打开能看到「周一～周日」上课时间的「个人课表 / 学生课表查询」页面，等待识别或点击下方按钮导入（账号密码仅在网页内使用，软件不会保存）。';

  static const String _kLastSchoolKey = 'course_last_school_v1';
  static const String _kCustomSchoolsKey = 'course_custom_schools_v1';

  static String normalizeUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://$trimmed';
  }

  static String searchPortalUrl(String schoolName) {
    final query = schoolName.trim().isEmpty
        ? '大学 教务系统官网'
        : '${schoolName.trim()} 教务系统官网';
    return 'https://cn.bing.com/search?q=${Uri.encodeComponent(query)}';
  }

  static SchoolPortal createSearchPortal(String schoolName) {
    final clean = schoolName.trim();
    return SchoolPortal(
      id: 'search_$clean',
      name: clean,
      url: searchPortalUrl(clean),
      systemHint: '联网搜索官网',
      tip: '在搜索结果中点击本校官方教务系统并登录，进入课表页后点击下方按钮导入。',
    );
  }

  static const List<SchoolPortal> builtIn = [
    // 北京
    SchoolPortal(
      id: 'ucas',
      name: '中国科学院大学',
      url: 'https://sep.ucas.ac.cn/',
      aliases: ['国科大', 'ucas', 'sep', 'gkd'],
      region: '北京',
      systemHint: 'SEP 选课系统',
      tip: '登录后在选课系统里点开「个人课表」（能看到周一～周日格子课表的页面）再点导入，不要停在「已选课程」列表页。',
      recommendedSchedulePresetId: 'ucas_830',
    ),
    SchoolPortal(
      id: 'pku',
      name: '北京大学',
      url: 'https://portal.pku.edu.cn/',
      aliases: ['北大', 'pku', 'bd'],
      region: '北京',
      systemHint: '校内信息门户',
      recommendedSchedulePresetId: 'std_800_50',
    ),
    SchoolPortal(
      id: 'thu',
      name: '清华大学',
      url: 'https://zhjw.cic.tsinghua.edu.cn/',
      aliases: ['清华', 'thu', 'qh'],
      region: '北京',
      systemHint: '综合教务系统',
      recommendedSchedulePresetId: 'std_800_50',
    ),
    SchoolPortal(
      id: 'ruc',
      name: '中国人民大学',
      url: 'https://v.ruc.edu.cn/',
      aliases: ['人大', 'ruc', 'rd'],
      region: '北京',
      systemHint: '微人大门户',
      recommendedSchedulePresetId: 'std_800_50',
    ),
    SchoolPortal(
      id: 'buaa',
      name: '北京航空航天大学',
      url: 'https://byxt.buaa.edu.cn/',
      aliases: ['北航', 'buaa', 'bh'],
      region: '北京',
      systemHint: '本研一体教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'bit',
      name: '北京理工大学',
      url: 'https://jwms.bit.edu.cn/',
      aliases: ['北理', '北理工', 'bit', 'blg'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'bnu',
      name: '北京师范大学',
      url: 'https://one.bnu.edu.cn/',
      aliases: ['北师大', '北师', 'bnu', 'bsd'],
      region: '北京',
      systemHint: '数字京师',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cau',
      name: '中国农业大学',
      url: 'https://jwgl.cau.edu.cn/',
      aliases: ['农大', '中农', 'cau'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'muc',
      name: '中央民族大学',
      url: 'https://jwxt.muc.edu.cn/',
      aliases: ['民大', '中央民大', 'muc'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'bupt',
      name: '北京邮电大学',
      url: 'https://jwgl.bupt.edu.cn/',
      aliases: ['北邮', 'bupt', 'by'],
      region: '北京',
      systemHint: '强智教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'ustb',
      name: '北京科技大学',
      url: 'https://jwgl.ustb.edu.cn/',
      aliases: ['北科', '北科大', 'ustb', 'bkd'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'bjtu',
      name: '北京交通大学',
      url: 'https://mis.bjtu.edu.cn/',
      aliases: ['北交', '北交大', 'bjtu'],
      region: '北京',
      systemHint: '信息门户',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cuc',
      name: '中国传媒大学',
      url: 'https://jwxt.cuc.edu.cn/',
      aliases: ['中传', '传媒', 'cuc'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cufe',
      name: '中央财经大学',
      url: 'https://xuanke.cufe.edu.cn/',
      aliases: ['央财', '中财', 'cufe'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'uibe',
      name: '对外经济贸易大学',
      url: 'https://jwgl.uibe.edu.cn/',
      aliases: ['贸大', '对外经贸', 'uibe'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cugb',
      name: '中国地质大学（北京）',
      url: 'https://jwxt.cugb.edu.cn/',
      aliases: ['地大北京', '北地', 'cugb'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cup',
      name: '中国石油大学（北京）',
      url: 'https://jwxt.cup.edu.cn/',
      aliases: ['石大北京', '中石油北京', 'cup'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'ncepu',
      name: '华北电力大学',
      url: 'https://jwxt.ncepu.edu.cn/',
      aliases: ['华电', 'ncepu'],
      region: '北京',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 上海
    SchoolPortal(
      id: 'fdu',
      name: '复旦大学',
      url: 'https://ehall.fudan.edu.cn/',
      aliases: ['复旦', 'fdu', 'fd'],
      region: '上海',
      systemHint: 'eHall 网上办事大厅',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'sjtu',
      name: '上海交通大学',
      url: 'https://i.sjtu.edu.cn/',
      aliases: ['上交', '交大', 'sjtu', 'sjd'],
      region: '上海',
      systemHint: '教学信息服务网',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'tongji',
      name: '同济大学',
      url: 'https://1.tongji.edu.cn/',
      aliases: ['同济', 'tongji', 'tj'],
      region: '上海',
      systemHint: '本研一体教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'ecnu',
      name: '华东师范大学',
      url: 'https://portal.ecnu.edu.cn/',
      aliases: ['华师大', '华东师大', 'ecnu'],
      region: '上海',
      systemHint: '公共数据库',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'sufe',
      name: '上海财经大学',
      url: 'https://eams.sufe.edu.cn/',
      aliases: ['上财', 'sufe'],
      region: '上海',
      systemHint: '树维教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'shanghaitech',
      name: '上海科技大学',
      url: 'https://eams.shanghaitech.edu.cn/',
      aliases: ['上科大', 'shanghaitech'],
      region: '上海',
      systemHint: '树维教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 天津
    SchoolPortal(
      id: 'nku',
      name: '南开大学',
      url: 'https://eamis.nankai.edu.cn/',
      aliases: ['南开', 'nku', 'nk'],
      region: '天津',
      systemHint: '树维教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'tju',
      name: '天津大学',
      url: 'https://classes.tju.edu.cn/',
      aliases: ['天大', 'tju', 'td'],
      region: '天津',
      systemHint: '办公网教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 浙江
    SchoolPortal(
      id: 'zju',
      name: '浙江大学',
      url: 'https://zdbk.zju.edu.cn/',
      aliases: ['浙大', 'zju', 'zd'],
      region: '浙江',
      systemHint: '现代教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'westlake',
      name: '西湖大学',
      url: 'https://my.westlake.edu.cn/',
      aliases: ['西湖', 'westlake'],
      region: '浙江',
      systemHint: '校园门户',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 江苏
    SchoolPortal(
      id: 'nju',
      name: '南京大学',
      url: 'https://ehall.nju.edu.cn/',
      aliases: ['南大', 'nju', 'nd'],
      region: '江苏',
      systemHint: '网上办事大厅',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'seu',
      name: '东南大学',
      url: 'https://ehall.seu.edu.cn/',
      aliases: ['东南', 'seu', 'dn'],
      region: '江苏',
      systemHint: '信息服务门户',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'nuaa',
      name: '南京航空航天大学',
      url: 'https://aao.nuaa.edu.cn/',
      aliases: ['南航', 'nuaa', 'nh'],
      region: '江苏',
      systemHint: '教务处',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'njust',
      name: '南京理工大学',
      url: 'https://jwgl.njust.edu.cn/',
      aliases: ['南理', '南理工', 'njust'],
      region: '江苏',
      systemHint: '强智教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'suda',
      name: '苏州大学',
      url: 'https://jw.suda.edu.cn/',
      aliases: ['苏大', 'suda'],
      region: '江苏',
      systemHint: '正方教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'hhu',
      name: '河海大学',
      url: 'https://jwxt.hhu.edu.cn/',
      aliases: ['河海', 'hhu'],
      region: '江苏',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'jiangnan',
      name: '江南大学',
      url: 'https://jwxt.jiangnan.edu.cn/',
      aliases: ['江南', 'jnu', 'jiangnan'],
      region: '江苏',
      systemHint: '正方教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cumt',
      name: '中国矿业大学',
      url: 'https://jwxt.cumt.edu.cn/',
      aliases: ['矿大', 'cumt'],
      region: '江苏',
      systemHint: '正方教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 安徽
    SchoolPortal(
      id: 'ustc',
      name: '中国科学技术大学',
      url: 'https://jw.ustc.edu.cn/',
      aliases: ['中科大', '科大', 'ustc', 'zkd'],
      region: '安徽',
      systemHint: '综合教务系统',
      recommendedSchedulePresetId: 'std_800_50',
    ),
    SchoolPortal(
      id: 'hfut',
      name: '合肥工业大学',
      url: 'https://jxglstu.hfut.edu.cn/',
      aliases: ['合工大', 'hfut'],
      region: '安徽',
      systemHint: '树维教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 湖北
    SchoolPortal(
      id: 'whu',
      name: '武汉大学',
      url: 'https://jwgl.whu.edu.cn/',
      aliases: ['武大', 'whu', 'wd'],
      region: '湖北',
      systemHint: '本科教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'hust',
      name: '华中科技大学',
      url: 'https://hub.hust.edu.cn/',
      aliases: ['华科', '华中大', 'hust', 'hk'],
      region: '湖北',
      systemHint: 'HUB 系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cug',
      name: '中国地质大学（武汉）',
      url: 'https://jwgl.cug.edu.cn/',
      aliases: ['地大武汉', '地大', 'cug'],
      region: '湖北',
      systemHint: '正方教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'ccnu',
      name: '华中师范大学',
      url: 'https://xk.ccnu.edu.cn/',
      aliases: ['华师', '华中师大', 'ccnu'],
      region: '湖北',
      systemHint: '正方教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'hzau',
      name: '华中农业大学',
      url: 'https://jwgl.hzau.edu.cn/',
      aliases: ['华农', '华中农大', 'hzau'],
      region: '湖北',
      systemHint: '正方教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 湖南
    SchoolPortal(
      id: 'csu',
      name: '中南大学',
      url: 'https://csujwc.its.csu.edu.cn/',
      aliases: ['中南', 'csu', 'zn'],
      region: '湖南',
      systemHint: '强智教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'hnu',
      name: '湖南大学',
      url: 'https://hdjw.hnu.edu.cn/',
      aliases: ['湖大', 'hnu', 'hd'],
      region: '湖南',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 广东
    SchoolPortal(
      id: 'sysu',
      name: '中山大学',
      url: 'https://jwxt.sysu.edu.cn/',
      aliases: ['中大', '中大教务', 'sysu'],
      region: '广东',
      systemHint: '本科教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'scut',
      name: '华南理工大学',
      url: 'https://jw.scut.edu.cn/',
      aliases: ['华工', '华南理工', 'scut'],
      region: '广东',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'jnu',
      name: '暨南大学',
      url: 'https://jwxt.jnu.edu.cn/',
      aliases: ['暨大', 'jnu'],
      region: '广东',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'szu',
      name: '深圳大学',
      url: 'https://ehall.szu.edu.cn/',
      aliases: ['深大', 'szu'],
      region: '广东',
      systemHint: '办事大厅',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'sustech',
      name: '南方科技大学',
      url: 'https://tis.sustech.edu.cn/',
      aliases: ['南科大', 'sustech'],
      region: '广东',
      systemHint: 'TIS 教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 福建 & 山东
    SchoolPortal(
      id: 'xmu',
      name: '厦门大学',
      url: 'https://jw.xmu.edu.cn/',
      aliases: ['厦大', 'xmu', 'xd'],
      region: '福建',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'sdu',
      name: '山东大学',
      url: 'https://service.sdu.edu.cn/',
      aliases: ['山大', 'sdu', 'sd'],
      region: '山东',
      systemHint: '信息化服务门户',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'ouc',
      name: '中国海洋大学',
      url: 'https://jwgl.ouc.edu.cn/',
      aliases: ['海大', '中国海洋', 'ouc'],
      region: '山东',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'upc',
      name: '中国石油大学（华东）',
      url: 'https://jwxt.upc.edu.cn/',
      aliases: ['石大华东', '中石油华东', 'upc'],
      region: '山东',
      systemHint: '强智教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 四川 & 重庆
    SchoolPortal(
      id: 'scu',
      name: '四川大学',
      url: 'https://zhjw.scu.edu.cn/',
      aliases: ['川大', 'scu', 'cd'],
      region: '四川',
      systemHint: 'URP 综合教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'uestc',
      name: '电子科技大学',
      url: 'https://eams.uestc.edu.cn/',
      aliases: ['成电', '电科', '电子科大', 'uestc'],
      region: '四川',
      systemHint: '树维教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'cqu',
      name: '重庆大学',
      url: 'https://my.cqu.edu.cn/',
      aliases: ['重大', 'cqu'],
      region: '重庆',
      systemHint: '重大教学网',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'swjtu',
      name: '西南交通大学',
      url: 'https://jwc.swjtu.edu.cn/',
      aliases: ['西南交大', 'swjtu'],
      region: '四川',
      systemHint: '教务网',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 陕西 & 甘肃
    SchoolPortal(
      id: 'xjtu',
      name: '西安交通大学',
      url: 'https://ehall.xjtu.edu.cn/',
      aliases: ['西交', '西交大', 'xjtu'],
      region: '陕西',
      systemHint: '师生综合服务大厅',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'nwpu',
      name: '西北工业大学',
      url: 'https://us.nwpu.edu.cn/',
      aliases: ['西工大', 'nwpu', 'xgd'],
      region: '陕西',
      systemHint: '翱翔教务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'xidian',
      name: '西安电子科技大学',
      url: 'https://ehall.xidian.edu.cn/',
      aliases: ['西电', 'xidian', 'xd'],
      region: '陕西',
      systemHint: '网上服务大厅',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'nwafu',
      name: '西北农林科技大学',
      url: 'https://jwgl.nwafu.edu.cn/',
      aliases: ['西农', 'nwafu'],
      region: '陕西',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'lzu',
      name: '兰州大学',
      url: 'https://jwk.lzu.edu.cn/',
      aliases: ['兰大', 'lzu', 'ld'],
      region: '甘肃',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    // 东北
    SchoolPortal(
      id: 'hit',
      name: '哈尔滨工业大学',
      url: 'https://jwts.hit.edu.cn/',
      aliases: ['哈工大', 'hit', 'hgd'],
      region: '黑龙江',
      systemHint: '本科教学服务',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'jlu',
      name: '吉林大学',
      url: 'https://iedu.jlu.edu.cn/',
      aliases: ['吉大', 'jlu', 'jd'],
      region: '吉林',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'dlut',
      name: '大连理工大学',
      url: 'https://jxgl.dlut.edu.cn/',
      aliases: ['大工', '大连理工', 'dlut'],
      region: '辽宁',
      systemHint: '教务系统',
      recommendedSchedulePresetId: 'std_800_45',
    ),
    SchoolPortal(
      id: 'neu',
      name: '东北大学',
      url: 'https://eone.neu.edu.cn/',
      aliases: ['东大', '东北大', 'neu'],
      region: '辽宁',
      systemHint: '一网通办',
      recommendedSchedulePresetId: 'std_800_45',
    ),
  ];

  static List<SchoolPortal> filter(List<SchoolPortal> source, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return List<SchoolPortal>.from(source);

    int score(SchoolPortal s) {
      final name = s.name.toLowerCase();
      if (name == q) return 0;
      for (final a in s.aliases) {
        if (a.toLowerCase() == q) return 1;
      }
      if (name.startsWith(q)) return 2;
      for (final a in s.aliases) {
        if (a.toLowerCase().startsWith(q)) return 3;
      }
      if (name.contains(q)) return 4;
      for (final a in s.aliases) {
        if (a.toLowerCase().contains(q)) return 5;
      }
      if (s.region.toLowerCase().contains(q)) return 6;
      return 7;
    }

    final matched = source.where((s) => s.matches(q)).toList();
    matched.sort((a, b) => score(a).compareTo(score(b)));
    return matched;
  }

  static Future<SchoolPortal?> loadLastSchool() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kLastSchoolKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final portal = SchoolPortal.fromJson(Map<String, dynamic>.from(decoded));
      if (portal.name.isEmpty || portal.url.isEmpty) return null;
      return portal;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveLastSchool(SchoolPortal school) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastSchoolKey, jsonEncode(school.toJson()));
  }

  static Future<List<SchoolPortal>> loadCustomSchools() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCustomSchoolsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => SchoolPortal.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => s.id.isNotEmpty && s.name.isNotEmpty && s.url.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<SchoolPortal>> addCustomSchool(SchoolPortal school) async {
    final normalized = SchoolPortal(
      id: school.id,
      name: school.name.trim(),
      url: normalizeUrl(school.url),
      aliases: school.aliases,
      region: school.region.isNotEmpty ? school.region : '自定义',
      systemHint: school.systemHint.isNotEmpty ? school.systemHint : '自定义教务',
      tip: school.tip,
      isCustom: true,
    );
    final existing = await loadCustomSchools();
    final updated = <SchoolPortal>[
      normalized,
      ...existing.where(
        (s) => s.id != normalized.id && s.url != normalized.url,
      ),
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kCustomSchoolsKey,
      jsonEncode(updated.map((s) => s.toJson()).toList()),
    );
    return updated;
  }

  static Future<List<SchoolPortal>> removeCustomSchool(String id) async {
    final existing = await loadCustomSchools();
    final updated = existing.where((s) => s.id != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kCustomSchoolsKey,
      jsonEncode(updated.map((s) => s.toJson()).toList()),
    );
    return updated;
  }
}
