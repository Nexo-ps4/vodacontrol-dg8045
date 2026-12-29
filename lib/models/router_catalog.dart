/// Protocol family used to communicate with a router model.
enum RouterProtocolFamily {
  auto,
  zteLuaV9,          // ZTE V9+ Lua/XML (H1601P, H188A, H168N V3.5, F670L, F680)
  zteLegacyWeb,      // ZTE Legacy Web/GCH (W300, H108N, H168N V3.1, H299N, F660)
  huaweiAtp,         // Huawei ATP JSON/SCRAM (DG8045, HG630 V2, HG633, HG658 V2, HG531/532, DN8245V, DG8245X6)
  huaweiOnt,         // Huawei EchoLife GPON/ONT & legacy HG520/HG530
  zyxelWeb,          // Zyxel DAL JSON / Web (VMG3625-T20A/T50B, DX3301-T0, P-660HNU-T1)
  tpLinkArcherLuci,  // TP-Link Archer AX LuCI stok (Archer AX72)
  tpLinkWeb,         // TP-Link TD-W / VN020-F3 CGI & Basic/Form Web
  dlinkWeb,          // D-Link DSL-224/245GE/2640U/2730U/2740U/2750U/2790U / Etisalat 4Q2T
  nokiaOnt,          // Nokia G-140W-C / G-240W-C / G-1425G ONT
  fiberHomeOnt,      // FiberHome HG6145D2 / AN5506-02FG, Tianyi TG7161U, Greenpacket IL-410TD-A
  thomsonTechnicolor // Thomson TG585 v7/v8, Technicolor TG582n, BeWan iBox
}

class RouterModelSpec {
  final String id;
  final String brand;
  final String modelName;
  final RouterProtocolFamily family;
  final String defaultIp;
  final List<String> defaultUsernames;
  final bool has5Ghz;
  final bool isFiberOnt;

  const RouterModelSpec({
    required this.id,
    required this.brand,
    required this.modelName,
    required this.family,
    this.defaultIp = '192.168.1.1',
    this.defaultUsernames = const ['admin', 'vodafone', 'user'],
    this.has5Ghz = false,
    this.isFiberOnt = false,
  });

  String get fullName => '$brand $modelName';

  bool get isNativeFullDriver =>
      family == RouterProtocolFamily.zteLuaV9 ||
      family == RouterProtocolFamily.huaweiAtp ||
      family == RouterProtocolFamily.tpLinkArcherLuci;
}

class RouterCatalog {
  static const String autoId = 'auto';

  static const List<String> brands = [
    'ZTE',
    'Huawei',
    'Zyxel',
    'TP-Link',
    'D-Link',
    'Nokia',
    'FiberHome',
    'Tianyi',
    'Greenpacket',
    'Thomson',
    'Technicolor',
    'BeWan',
  ];

  static const List<RouterModelSpec> all = [
    // ────────── ZTE (14 models) ──────────
    RouterModelSpec(
      id: 'zte_h1601p',
      brand: 'ZTE',
      modelName: 'ZXHN H1601P',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['vodafone', 'admin', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'zte_w300',
      brand: 'ZTE',
      modelName: 'ZXV10 W300',
      family: RouterProtocolFamily.zteLegacyWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'zte_h108n',
      brand: 'ZTE',
      modelName: 'ZXHN H108N',
      family: RouterProtocolFamily.zteLegacyWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'zte_h108n_v25',
      brand: 'ZTE',
      modelName: 'ZXHN H108N V2.5',
      family: RouterProtocolFamily.zteLegacyWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'zte_h168n_v31',
      brand: 'ZTE',
      modelName: 'ZXHN H168N V3.1',
      family: RouterProtocolFamily.zteLegacyWeb,
      defaultUsernames: ['admin', 'vodafone', 'user'],
    ),
    RouterModelSpec(
      id: 'zte_h168n_v35',
      brand: 'ZTE',
      modelName: 'ZXHN H168N V3.5',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['admin', 'vodafone', 'user'],
    ),
    RouterModelSpec(
      id: 'zte_h188a',
      brand: 'ZTE',
      modelName: 'ZXHN H188A',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'zte_h188a_v2',
      brand: 'ZTE',
      modelName: 'ZXHN H188A V2',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'zte_h188a_v21',
      brand: 'ZTE',
      modelName: 'ZXHN H188A V2.1',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'zte_h188a_v6',
      brand: 'ZTE',
      modelName: 'ZXHN H188A V6',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'zte_h299n',
      brand: 'ZTE',
      modelName: 'ZXHN H299N',
      family: RouterProtocolFamily.zteLegacyWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'zte_f660',
      brand: 'ZTE',
      modelName: 'ZXHN F660',
      family: RouterProtocolFamily.zteLegacyWeb,
      defaultUsernames: ['admin', 'user', 'root'],
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'zte_f670l',
      brand: 'ZTE',
      modelName: 'ZXHN F670L',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['admin', 'user', 'root'],
      has5Ghz: true,
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'zte_f680',
      brand: 'ZTE',
      modelName: 'ZXHN F680',
      family: RouterProtocolFamily.zteLuaV9,
      defaultUsernames: ['admin', 'user', 'root'],
      has5Ghz: true,
      isFiberOnt: true,
    ),

    // ────────── Huawei (19 models) ──────────
    RouterModelSpec(
      id: 'huawei_hg520b',
      brand: 'Huawei',
      modelName: 'HG520b',
      family: RouterProtocolFamily.huaweiOnt,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg520c',
      brand: 'Huawei',
      modelName: 'HG520c',
      family: RouterProtocolFamily.huaweiOnt,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg530',
      brand: 'Huawei',
      modelName: 'HG530',
      family: RouterProtocolFamily.huaweiOnt,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg531_v1',
      brand: 'Huawei',
      modelName: 'HG531 V1',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg531s_v1',
      brand: 'Huawei',
      modelName: 'HG531s V1',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg532e',
      brand: 'Huawei',
      modelName: 'HG532e',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg532n',
      brand: 'Huawei',
      modelName: 'HG532n',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg630_v2',
      brand: 'Huawei',
      modelName: 'HG630 V2',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg633',
      brand: 'Huawei',
      modelName: 'HG633',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_hg658_v2',
      brand: 'Huawei',
      modelName: 'HG658 V2',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_dg8045',
      brand: 'Huawei',
      modelName: 'EchoLife DG8045',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['vodafone', 'admin', 'user'],
    ),
    RouterModelSpec(
      id: 'huawei_dn8245v',
      brand: 'Huawei',
      modelName: 'DN8245V',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'huawei_dn8245v_56',
      brand: 'Huawei',
      modelName: 'DN8245V-56',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'huawei_dg8245x6',
      brand: 'Huawei',
      modelName: 'DG8245X6',
      family: RouterProtocolFamily.huaweiAtp,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'huawei_hg8145v5',
      brand: 'Huawei',
      modelName: 'EchoLife HG8145V5',
      family: RouterProtocolFamily.huaweiOnt,
      defaultIp: '192.168.100.1',
      defaultUsernames: ['root', 'telecomadmin', 'admin'],
      has5Ghz: true,
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'huawei_hg8145x6_10',
      brand: 'Huawei',
      modelName: 'EchoLife HG8145X6-10',
      family: RouterProtocolFamily.huaweiOnt,
      defaultIp: '192.168.100.1',
      defaultUsernames: ['root', 'telecomadmin', 'admin'],
      has5Ghz: true,
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'huawei_hg8245h',
      brand: 'Huawei',
      modelName: 'EchoLife HG8245H',
      family: RouterProtocolFamily.huaweiOnt,
      defaultIp: '192.168.100.1',
      defaultUsernames: ['root', 'telecomadmin', 'admin'],
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'huawei_hg8245h5',
      brand: 'Huawei',
      modelName: 'EchoLife HG8245H5',
      family: RouterProtocolFamily.huaweiOnt,
      defaultIp: '192.168.100.1',
      defaultUsernames: ['root', 'telecomadmin', 'admin'],
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'huawei_hg8245v5',
      brand: 'Huawei',
      modelName: 'EchoLife HG8245V5',
      family: RouterProtocolFamily.huaweiOnt,
      defaultIp: '192.168.100.1',
      defaultUsernames: ['root', 'telecomadmin', 'admin'],
      has5Ghz: true,
      isFiberOnt: true,
    ),

    // ────────── Zyxel (4 models) ──────────
    RouterModelSpec(
      id: 'zyxel_p660hnu_t1',
      brand: 'Zyxel',
      modelName: 'P-660HNU-T1',
      family: RouterProtocolFamily.zyxelWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'zyxel_vmg3625_t20a',
      brand: 'Zyxel',
      modelName: 'VMG3625-T20A',
      family: RouterProtocolFamily.zyxelWeb,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'zyxel_vmg3625_t50b',
      brand: 'Zyxel',
      modelName: 'VMG3625-T50B',
      family: RouterProtocolFamily.zyxelWeb,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'zyxel_dx3301_t0',
      brand: 'Zyxel',
      modelName: 'DX3301-T0',
      family: RouterProtocolFamily.zyxelWeb,
      defaultUsernames: ['admin', 'vodafone', 'user'],
      has5Ghz: true,
    ),

    // ────────── TP-Link (7 models) ──────────
    RouterModelSpec(
      id: 'tplink_archer_ax72',
      brand: 'TP-Link',
      modelName: 'Archer AX72',
      family: RouterProtocolFamily.tpLinkArcherLuci,
      defaultIp: '192.168.0.1',
      defaultUsernames: ['admin'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'tplink_td_w8901n',
      brand: 'TP-Link',
      modelName: 'TD-W8901N',
      family: RouterProtocolFamily.tpLinkWeb,
      defaultUsernames: ['admin'],
    ),
    RouterModelSpec(
      id: 'tplink_td_w8951nd',
      brand: 'TP-Link',
      modelName: 'TD-W8951ND',
      family: RouterProtocolFamily.tpLinkWeb,
      defaultUsernames: ['admin'],
    ),
    RouterModelSpec(
      id: 'tplink_td_w8961n',
      brand: 'TP-Link',
      modelName: 'TD-W8961N',
      family: RouterProtocolFamily.tpLinkWeb,
      defaultUsernames: ['admin'],
    ),
    RouterModelSpec(
      id: 'tplink_td_w9950',
      brand: 'TP-Link',
      modelName: 'TD-W9950',
      family: RouterProtocolFamily.tpLinkWeb,
      defaultUsernames: ['admin'],
    ),
    RouterModelSpec(
      id: 'tplink_td_w9960',
      brand: 'TP-Link',
      modelName: 'TD-W9960',
      family: RouterProtocolFamily.tpLinkWeb,
      defaultUsernames: ['admin'],
    ),
    RouterModelSpec(
      id: 'tplink_vn020_f3',
      brand: 'TP-Link',
      modelName: 'VN020-F3',
      family: RouterProtocolFamily.tpLinkWeb,
      defaultUsernames: ['admin', 'user'],
    ),

    // ────────── D-Link (8 models) ──────────
    RouterModelSpec(
      id: 'dlink_etisalat_4q2t',
      brand: 'D-Link',
      modelName: 'Etisalat 4Q2T',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'etisalat', 'user'],
    ),
    RouterModelSpec(
      id: 'dlink_dsl_224',
      brand: 'D-Link',
      modelName: 'DSL-224',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'dlink_dsl_245ge',
      brand: 'D-Link',
      modelName: 'DSL-245GE',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'user'],
      has5Ghz: true,
    ),
    RouterModelSpec(
      id: 'dlink_dsl_2640u',
      brand: 'D-Link',
      modelName: 'DSL-2640U',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'dlink_dsl_2730u',
      brand: 'D-Link',
      modelName: 'DSL-2730U',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'dlink_dsl_2740u',
      brand: 'D-Link',
      modelName: 'DSL-2740U',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'dlink_dsl_2750u',
      brand: 'D-Link',
      modelName: 'DSL-2750U',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'user'],
    ),
    RouterModelSpec(
      id: 'dlink_dsl_2790u',
      brand: 'D-Link',
      modelName: 'DSL-2790U',
      family: RouterProtocolFamily.dlinkWeb,
      defaultUsernames: ['admin', 'user'],
    ),

    // ────────── Nokia (3 models) ──────────
    RouterModelSpec(
      id: 'nokia_g140w_c',
      brand: 'Nokia',
      modelName: 'G-140W-C',
      family: RouterProtocolFamily.nokiaOnt,
      defaultUsernames: ['admin', 'AdminGPON', 'user'],
      has5Ghz: true,
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'nokia_g240w_c',
      brand: 'Nokia',
      modelName: 'G-240W-C',
      family: RouterProtocolFamily.nokiaOnt,
      defaultUsernames: ['admin', 'AdminGPON', 'user'],
      has5Ghz: true,
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'nokia_g1425g',
      brand: 'Nokia',
      modelName: 'G-1425G',
      family: RouterProtocolFamily.nokiaOnt,
      defaultUsernames: ['admin', 'AdminGPON', 'user'],
      has5Ghz: true,
      isFiberOnt: true,
    ),

    // ────────── FiberHome (2 models) ──────────
    RouterModelSpec(
      id: 'fiberhome_hg6145d2',
      brand: 'FiberHome',
      modelName: 'HG6145D2',
      family: RouterProtocolFamily.fiberHomeOnt,
      defaultUsernames: ['admin', 'user', 'telecomadmin'],
      has5Ghz: true,
      isFiberOnt: true,
    ),
    RouterModelSpec(
      id: 'fiberhome_an5506_02fg',
      brand: 'FiberHome',
      modelName: 'AN5506-02FG',
      family: RouterProtocolFamily.fiberHomeOnt,
      defaultUsernames: ['admin', 'user', 'telecomadmin'],
      isFiberOnt: true,
    ),

    // ────────── Tianyi (1 model) ──────────
    RouterModelSpec(
      id: 'tianyi_tg7161u',
      brand: 'Tianyi',
      modelName: 'TG7161U ONT',
      family: RouterProtocolFamily.fiberHomeOnt,
      defaultUsernames: ['admin', 'user', 'telecomadmin'],
      has5Ghz: true,
      isFiberOnt: true,
    ),

    // ────────── Greenpacket (1 model) ──────────
    RouterModelSpec(
      id: 'greenpacket_il410td_a',
      brand: 'Greenpacket',
      modelName: 'IL-410TD-A',
      family: RouterProtocolFamily.fiberHomeOnt,
      defaultUsernames: ['admin', 'user'],
      has5Ghz: true,
    ),

    // ────────── Thomson (2 models) ──────────
    RouterModelSpec(
      id: 'thomson_tg585_v7',
      brand: 'Thomson',
      modelName: 'TG585 v7',
      family: RouterProtocolFamily.thomsonTechnicolor,
      defaultUsernames: ['Administrator', 'admin', 'user'],
    ),
    RouterModelSpec(
      id: 'thomson_tg585_v8',
      brand: 'Thomson',
      modelName: 'TG585 v8',
      family: RouterProtocolFamily.thomsonTechnicolor,
      defaultUsernames: ['Administrator', 'admin', 'user'],
    ),

    // ────────── Technicolor (1 model) ──────────
    RouterModelSpec(
      id: 'technicolor_tg582n',
      brand: 'Technicolor',
      modelName: 'TG582n',
      family: RouterProtocolFamily.thomsonTechnicolor,
      defaultUsernames: ['Administrator', 'admin', 'user'],
    ),

    // ────────── BeWan (1 model) ──────────
    RouterModelSpec(
      id: 'bewan_ibox',
      brand: 'BeWan',
      modelName: 'iBox',
      family: RouterProtocolFamily.thomsonTechnicolor,
      defaultUsernames: ['admin', 'user'],
    ),
  ];

  static RouterModelSpec? byId(String? id) {
    if (id == null || id.isEmpty || id == autoId) return null;
    for (final m in all) {
      if (m.id == id) return m;
    }
    return null;
  }

  static List<RouterModelSpec> filter({String? brand, String query = ''}) {
    final q = query.trim().toLowerCase();
    return all.where((m) {
      if (brand != null && brand.isNotEmpty && m.brand != brand) return false;
      if (q.isEmpty) return true;
      return m.fullName.toLowerCase().contains(q) ||
          m.modelName.toLowerCase().contains(q) ||
          m.brand.toLowerCase().contains(q);
    }).toList();
  }
}
