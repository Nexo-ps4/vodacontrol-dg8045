import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dg8045_controller/models/router_catalog.dart';
import 'package:dg8045_controller/models/router_models.dart';
import 'package:dg8045_controller/services/auto_router_client.dart';
import 'package:dg8045_controller/services/universal_router_client.dart';
import 'package:dg8045_controller/services/zte_h1601p_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ZteH1601pClient pure helpers', () {
    test('computeLoginHash matches ZTE SHA256(password + login_token)', () {
      final hash = ZteH1601pClient.computeLoginHash('kYR2hSSc', '98765432');
      expect(hash.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(hash), isTrue);
    });

    test('extractLoginToken parses ajax_response_xml_root', () {
      const xml =
          '<?xml version="1.0"?><ajax_response_xml_root>48291047</ajax_response_xml_root>';
      expect(ZteH1601pClient.extractLoginToken(xml), '48291047');
    });

    test('parseXmlObject parses ParaName/ParaValue instances', () {
      const xml = '''
<ajax_response_xml_root>
  <OBJ_WLANAP_ID>
    <Instance>
      <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP1</ParaValue>
      <ParaName>ESSID</ParaName><ParaValue>Vodafone_VDSL</ParaValue>
      <ParaName>Enable</ParaName><ParaValue>1</ParaValue>
    </Instance>
    <Instance>
      <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP5</ParaValue>
      <ParaName>ESSID</ParaName><ParaValue>Vodafone_VDSL_5G</ParaValue>
      <ParaName>Enable</ParaName><ParaValue>1</ParaValue>
    </Instance>
  </OBJ_WLANAP_ID>
</ajax_response_xml_root>''';
      final list = ZteH1601pClient.parseXmlObject(xml, 'OBJ_WLANAP_ID');
      expect(list.length, 2);
      expect(list[0]['ESSID'], 'Vodafone_VDSL');
      expect(list[1]['ESSID'], 'Vodafone_VDSL_5G');
    });

    test('extractTokensFromText decodes ZTE JS hex escape sequences', () {
      const html = r'''
        <script>
          var _sessionTOKEN = "\x74\x6f\x6b\x31\x32\x33";
          var _sessionTmpToken = "\x73\x74\x39\x38\x37";
        </script>
      ''';
      final tk = ZteH1601pClient.extractTokensFromText(html);
      expect(tk.sessionToken, 'tok123');
      expect(tk.tmpToken, 'st987');
    });
  });

  group('ZteH1601pClient & AutoRouterClient end-to-end against mock ZTE H1601P', () {
    late HttpServer server;
    late String baseUrl;
    var radio24 = '1';
    var radio5 = '1';
    var standard24 = 'b,g,n,ax';
    var opRates24 = '';
    var bandwidth24 = 'Auto';
    var ssid24 = 'Vodafone_VDSL';
    var dns1 = '192.168.1.1';
    var dns2 = '0.0.0.0';
    var parentalRules = <Map<String, String>>[];
    var globalUrlRules = <Map<String, String>>[];
    var aclPolicies = <String, String>{};
    var macRules = <Map<String, String>>[];
    var qosEnabled = '0';
    var qosScheduler = 'SP';
    var qosShapers = <Map<String, String>>[];
    var qosPolicers = <Map<String, String>>[];
    var qosClassRules = <Map<String, String>>[];
    var sawTestCookie = false;
    var rebootCalled = false;
    var simulateLocked = false;

    setUp(() async {
      radio24 = '1';
      radio5 = '1';
      standard24 = 'b,g,n,ax';
      opRates24 = '';
      bandwidth24 = 'Auto';
      ssid24 = 'Vodafone_VDSL';
      dns1 = '192.168.1.1';
      dns2 = '0.0.0.0';
      parentalRules = [];
      globalUrlRules = [];
      aclPolicies = {
        'DEV.WIFI.AP1': 'Disabled',
        'DEV.WIFI.AP5': 'Disabled',
      };
      macRules = [];
      qosEnabled = '0';
      qosScheduler = 'SP';
      qosShapers = [];
      qosPolicers = [];
      qosClassRules = [];
      sawTestCookie = false;
      rebootCalled = false;
      simulateLocked = false;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';

      const validPass = 'kYR2hSSc';
      const loginSalt = '12345678';
      final expectedHash =
          ZteH1601pClient.computeLoginHash(validPass, loginSalt);

      server.listen((HttpRequest req) async {
        final cookieHdr = req.headers.value(HttpHeaders.cookieHeader) ?? '';
        if (cookieHdr.contains('_TESTCOOKIESUPPORT=1')) {
          sawTestCookie = true;
        }
        final type = req.uri.queryParameters['_type'] ?? '';
        final tag = req.uri.queryParameters['_tag'] ?? '';
        final body = await utf8.decoder.bind(req).join();
        final form = Uri.splitQueryString(body);

        void sendText(String content, {String ct = 'application/xml'}) {
          req.response.statusCode = 200;
          req.response.headers.set('Content-Type', ct);
          req.response.write(content);
          req.response.close();
        }

        if (req.uri.path == '/' && type.isEmpty) {
          sendText(
            '<html><head><title>ZXHN H1601P</title></head>'
            '<body><script>var _sessionTOKEN="tok_123";var _sessionTmpToken="tmp_456";</script>'
            '<input id="Frm_Username"><input id="Frm_Password"></body></html>',
            ct: 'text/html',
          );
          return;
        }

        if (type == 'loginData' && tag == 'login_entry') {
          if (req.method == 'GET') {
            sendText(
              jsonEncode({
                'sess_token': 'tok_123',
                'lockingTime': simulateLocked ? 60 : 0,
              }),
              ct: 'application/json',
            );
            return;
          }
          if (req.method == 'POST') {
            if (form['Username'] == 'vodafone' &&
                form['Password'] == expectedHash) {
              req.response.headers.add('Set-Cookie', 'SID=zte_sid_ok; Path=/');
              sendText(
                jsonEncode({
                  'login_need_refresh': true,
                  'sess_token': 'tok_auth_999',
                }),
                ct: 'application/json',
              );
            } else {
              sendText(
                jsonEncode({
                  'login_need_refresh': false,
                  'loginErrMsg': 'Username or password is wrong.',
                }),
                ct: 'application/json',
              );
            }
            return;
          }
        }

        if (type == 'loginData' && tag == 'login_token') {
          sendText('<ajax_response_xml_root>$loginSalt</ajax_response_xml_root>');
          return;
        }

        if (type == 'loginData' && tag == 'logout_entry') {
          sendText(jsonEncode({'need_refresh': true}), ct: 'application/json');
          return;
        }

        if (type == 'menuView') {
          sendText(
            '<div><script>_sessionTOKEN="tok_auth_999";</script></div>',
            ct: 'text/html',
          );
          return;
        }

        if (type == 'menuData') {
          switch (tag) {
            case 'devmgr_statusmgr_lua.lua':
              sendText('''<ajax_response_xml_root><OBJ_DEVINFO_ID><Instance>
<ParaName>ModelName</ParaName><ParaValue>ZXHN H1601P</ParaValue>
<ParaName>SerialNumber</ParaName><ParaValue>ZTE9GAPT4L26070</ParaValue>
<ParaName>SoftwareVer</ParaName><ParaValue>V9.0.10P1_VF</ParaValue>
<ParaName>HardwareVer</ParaName><ParaValue>V1.0</ParaValue>
<ParaName>PoweronTime</ParaName><ParaValue>86400</ParaValue>
<ParaName>MemUsage</ParaName><ParaValue>42</ParaValue>
</Instance></OBJ_DEVINFO_ID></ajax_response_xml_root>''');
              return;

            case 'dsl_interface_status_lua.lua':
              sendText('''<ajax_response_xml_root><OBJ_DSLINTERFACE_ID><Instance>
<ParaName>Status</ParaName><ParaValue>Up</ParaValue>
<ParaName>ModulationType</ParaName><ParaValue>VDSL2</ParaValue>
<ParaName>Downstream_current_rate</ParaName><ParaValue>71680</ParaValue>
<ParaName>Upstream_current_rate</ParaName><ParaValue>10240</ParaValue>
<ParaName>Downstream_max_rate</ParaName><ParaValue>105000</ParaValue>
<ParaName>Upstream_max_rate</ParaName><ParaValue>24000</ParaValue>
<ParaName>Downstream_noise_margin</ParaName><ParaValue>156</ParaValue>
<ParaName>Upstream_noise_margin</ParaName><ParaValue>192</ParaValue>
<ParaName>Downstream_attenuation</ParaName><ParaValue>84</ParaValue>
<ParaName>Upstream_attenuation</ParaName><ParaValue>52</ParaValue>
</Instance></OBJ_DSLINTERFACE_ID></ajax_response_xml_root>''');
              return;

            case 'wan_internetstatus_lua.lua':
              sendText('''<ajax_response_xml_root><ID_WAN_COMFIG><Instance>
<ParaName>_InstID</ParaName><ParaValue>IGD.WD1.WCD1.WCPPP1</ParaValue>
<ParaName>IsDefGW</ParaName><ParaValue>1</ParaValue>
<ParaName>ConnStatus</ParaName><ParaValue>Connected</ParaValue>
<ParaName>Addressingtype</ParaName><ParaValue>PPPoE</ParaValue>
<ParaName>IPAddress</ParaName><ParaValue>197.45.88.12</ParaValue>
<ParaName>GateWay</ParaName><ParaValue>197.45.0.1</ParaValue>
<ParaName>DNS1</ParaName><ParaValue>62.240.110.197</ParaValue>
<ParaName>DNS2</ParaName><ParaValue>62.240.110.198</ParaValue>
<ParaName>UserName</ParaName><ParaValue>0223456789@vodafone.com.eg</ParaValue>
</Instance></ID_WAN_COMFIG></ajax_response_xml_root>''');
              return;

            case 'wlan_wlanbasiconoff_lua.lua':
              if (req.method == 'POST') {
                radio24 = form['RadioStatus_0'] ?? radio24;
                radio5 = form['RadioStatus_1'] ?? radio5;
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              sendText('''<ajax_response_xml_root><OBJ_WLANCONFIGDRV_ID>
<Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD1</ParaValue>
<ParaName>Band</ParaName><ParaValue>2.4GHz</ParaValue>
<ParaName>RadioStatus</ParaName><ParaValue>$radio24</ParaValue></Instance>
<Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD2</ParaValue>
<ParaName>Band</ParaName><ParaValue>5GHz</ParaValue>
<ParaName>RadioStatus</ParaName><ParaValue>$radio5</ParaValue></Instance>
</OBJ_WLANCONFIGDRV_ID></ajax_response_xml_root>''');
              return;

            case 'wlan_wlansssidconf_lua.lua':
              if (req.method == 'POST') {
                if (form['_InstID'] == 'DEV.WIFI.AP1') {
                  ssid24 = form['ESSID'] ?? ssid24;
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              sendText('''<ajax_response_xml_root>
<OBJ_WLANAP_ID>
  <Instance>
    <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP1</ParaValue>
    <ParaName>ESSID</ParaName><ParaValue>$ssid24</ParaValue>
    <ParaName>Enable</ParaName><ParaValue>1</ParaValue>
    <ParaName>ESSIDHideEnable</ParaName><ParaValue>0</ParaValue>
    <ParaName>BeaconType</ParaName><ParaValue>WPAand11i</ParaValue>
    <ParaName>VapIsolationEnable</ParaName><ParaValue>0</ParaValue>
  </Instance>
  <Instance>
    <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP5</ParaValue>
    <ParaName>ESSID</ParaName><ParaValue>Vodafone_VDSL_5G</ParaValue>
    <ParaName>Enable</ParaName><ParaValue>1</ParaValue>
    <ParaName>ESSIDHideEnable</ParaName><ParaValue>0</ParaValue>
    <ParaName>BeaconType</ParaName><ParaValue>WPAand11i</ParaValue>
    <ParaName>VapIsolationEnable</ParaName><ParaValue>0</ParaValue>
  </Instance>
</OBJ_WLANAP_ID>
<OBJ_WLANPSK_ID>
  <Instance>
    <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP1.PSK1</ParaValue>
    <ParaName>KeyPassphrase</ParaName><ParaValue>Z4FSGDNZuCSGs3Tc</ParaValue>
  </Instance>
  <Instance>
    <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP5.PSK1</ParaValue>
    <ParaName>KeyPassphrase</ParaName><ParaValue>Z4FSGDNZuCSGs3Tc</ParaValue>
  </Instance>
</OBJ_WLANPSK_ID></ajax_response_xml_root>''');
              return;

            case 'wlan_wlanbasicadconf_lua.lua':
              if (req.method == 'POST') {
                standard24 = form['Standard'] ?? standard24;
                opRates24 = form['OpDataRates'] ?? opRates24;
                bandwidth24 = form['BandWidth'] ?? bandwidth24;
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              sendText('''<ajax_response_xml_root><OBJ_WLANSETTING_ID>
<Instance>
  <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD1</ParaValue>
  <ParaName>Band</ParaName><ParaValue>2.4GHz</ParaValue>
  <ParaName>Standard</ParaName><ParaValue>$standard24</ParaValue>
  <ParaName>BasicDataRates</ParaName><ParaValue>1,2</ParaValue>
  <ParaName>OpDataRates</ParaName><ParaValue>$opRates24</ParaValue>
  <ParaName>AutoChannelEnabled</ParaName><ParaValue>1</ParaValue>
  <ParaName>Channel</ParaName><ParaValue>6</ParaValue>
  <ParaName>BandWidth</ParaName><ParaValue>$bandwidth24</ParaValue>
  <ParaName>TxPower</ParaName><ParaValue>100%</ParaValue>
</Instance>
<Instance>
  <ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD2</ParaValue>
  <ParaName>Band</ParaName><ParaValue>5GHz</ParaValue>
  <ParaName>Standard</ParaName><ParaValue>a,n,ac,ax</ParaValue>
  <ParaName>BasicDataRates</ParaName><ParaValue>6,12,24</ParaValue>
  <ParaName>OpDataRates</ParaName><ParaValue></ParaValue>
  <ParaName>AutoChannelEnabled</ParaName><ParaValue>0</ParaValue>
  <ParaName>Channel</ParaName><ParaValue>36</ParaValue>
  <ParaName>BandWidth</ParaName><ParaValue>80MHz</ParaValue>
  <ParaName>TxPower</ParaName><ParaValue>100%</ParaValue>
</Instance>
</OBJ_WLANSETTING_ID></ajax_response_xml_root>''');
              return;

            case 'accessdev_landevs_lua.lua':
              sendText('''<ajax_response_xml_root><OBJ_ACCESSDEV_ID><Instance>
<ParaName>HostName</ParaName><ParaValue>PS5-LivingRoom</ParaValue>
<ParaName>IPAddress</ParaName><ParaValue>192.168.1.10</ParaValue>
<ParaName>MACAddress</ParaName><ParaValue>AA:BB:CC:11:22:33</ParaValue>
<ParaName>AliasName</ParaName><ParaValue>LAN1</ParaValue>
</Instance></OBJ_ACCESSDEV_ID></ajax_response_xml_root>''');
              return;

            case 'wlan_client_stat_lua.lua':
              sendText('''<ajax_response_xml_root><OBJ_WLAN_AD_ID><Instance>
<ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP5.AD1</ParaValue>
<ParaName>AliasName</ParaName><ParaValue>DEV.WIFI.AP5</ParaValue>
<ParaName>HostName</ParaName><ParaValue>Pixel-9-Pro</ParaValue>
<ParaName>IPAddress</ParaName><ParaValue>192.168.1.22</ParaValue>
<ParaName>MACAddress</ParaName><ParaValue>11:22:33:44:55:66</ParaValue>
<ParaName>RSSI</ParaName><ParaValue>-52</ParaValue>
<ParaName>TXBytes</ParaName><ParaValue>2500000000</ParaValue>
<ParaName>RXBytes</ParaName><ParaValue>300000000</ParaValue>
</Instance></OBJ_WLAN_AD_ID></ajax_response_xml_root>''');
              return;

            case 'firewall_parentctrl_lua.lua':
              if (req.method == 'POST') {
                if (form['IF_ACTION'] == 'Apply') {
                  final id = (form['_InstID'] ?? '-1') == '-1'
                      ? 'IGD.PCTRL${DateTime.now().microsecondsSinceEpoch}'
                      : form['_InstID']!;
                  parentalRules.removeWhere((r) => r['_InstID'] == id);
                  parentalRules.add({
                    '_InstID': id,
                    'Enable': form['Enable'] ?? '1',
                    'Name': form['Name'] ?? 'Rule',
                    'ChildId': form['ChildId'] ?? '',
                    'FilterMode': form['FilterMode'] ?? 'NotAllowed',
                    'Week': form['Week'] ?? '127',
                    'StartHour': form['StartHour'] ?? '0',
                    'StartMin': form['StartMin'] ?? '0',
                    'EndHour': form['EndHour'] ?? '23',
                    'EndMin': form['EndMin'] ?? '59',
                    for (var i = 0; i < 10; i++)
                      if ((form['URL$i'] ?? '').isNotEmpty) 'URL$i': form['URL$i']!,
                  });
                } else if (form['IF_ACTION'] == 'Delete') {
                  parentalRules
                      .removeWhere((r) => r['_InstID'] == form['_InstID']);
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              final insts = parentalRules
                  .map((r) => '<Instance>'
                      '${r.entries.map((e) => '<ParaName>${e.key}</ParaName><ParaValue>${e.value}</ParaValue>').join()}'
                      '</Instance>')
                  .join();
              sendText(
                  '<ajax_response_xml_root><OBJ_PARENT_CONTROL_ID>$insts</OBJ_PARENT_CONTROL_ID></ajax_response_xml_root>');
              return;

            case 'firewall_urlfilter_m.lua':
              if (req.method == 'POST') {
                if (form['IF_ACTION'] == 'Apply') {
                  final id = 'IGD.URL${DateTime.now().microsecondsSinceEpoch}';
                  globalUrlRules.add({
                    '_InstID': id,
                    'Name': form['Name'] ?? '',
                    'Url': form['Url'] ?? '',
                  });
                } else if (form['IF_ACTION'] == 'Delete') {
                  globalUrlRules
                      .removeWhere((u) => u['_InstID'] == form['_InstID']);
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              final urlXml = globalUrlRules
                  .map((u) => '<Instance>'
                      '<ParaName>_InstID</ParaName><ParaValue>${u['_InstID']}</ParaValue>'
                      '<ParaName>Name</ParaName><ParaValue>${u['Name']}</ParaValue>'
                      '<ParaName>Url</ParaName><ParaValue>${u['Url']}</ParaValue>'
                      '</Instance>')
                  .join();
              sendText(
                  '<ajax_response_xml_root><OBJ_FWURL_ID>$urlXml</OBJ_FWURL_ID></ajax_response_xml_root>');
              return;

            case 'wlan_macfilteraclpolicy_lua.lua':
              if (req.method == 'POST') {
                final count = int.tryParse(form['_InstNum'] ?? '0') ?? 0;
                for (var i = 0; i < count; i++) {
                  final id = form['_InstID_$i'];
                  final pol = form['ACLPolicy_$i'];
                  if (id != null && pol != null) aclPolicies[id] = pol;
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              final polXml = aclPolicies.entries
                  .map((e) =>
                      '<Instance><ParaName>_InstID</ParaName><ParaValue>${e.key}</ParaValue>'
                      '<ParaName>ACLPolicy</ParaName><ParaValue>${e.value}</ParaValue></Instance>')
                  .join();
              sendText(
                  '<ajax_response_xml_root><OBJ_WLANMACFILTER_POLICY_ID>$polXml</OBJ_WLANMACFILTER_POLICY_ID></ajax_response_xml_root>');
              return;

            case 'wlan_macfilterrule_lua.lua':
              if (req.method == 'POST') {
                if (form['IF_ACTION'] == 'Apply') {
                  macRules.add({
                    '_InstID': 'IGD.WMAC${macRules.length + 1}',
                    'MACAddress': form['MACAddress'] ?? '',
                    'Name': form['Name'] ?? '',
                    'Interface': form['Interface'] ?? '',
                  });
                } else if (form['IF_ACTION'] == 'Delete') {
                  macRules.removeWhere((r) => r['_InstID'] == form['_InstID']);
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              final ruleXml = macRules
                  .map((r) =>
                      '<Instance><ParaName>_InstID</ParaName><ParaValue>${r['_InstID']}</ParaValue>'
                      '<ParaName>MACAddress</ParaName><ParaValue>${r['MACAddress']}</ParaValue>'
                      '<ParaName>Name</ParaName><ParaValue>${r['Name']}</ParaValue>'
                      '<ParaName>Interface</ParaName><ParaValue>${r['Interface']}</ParaValue></Instance>')
                  .join();
              sendText(
                  '<ajax_response_xml_root><OBJ_WLANMACFILTER_ID>$ruleXml</OBJ_WLANMACFILTER_ID></ajax_response_xml_root>');
              return;

            case 'Localnet_LanMgrIpv4_DHCPBasicCfg_lua.lua':
              if (req.method == 'POST') {
                dns1 = form['DNSServer1'] ?? dns1;
                dns2 = form['DNSServer2'] ?? dns2;
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              sendText('''<ajax_response_xml_root><OBJ_Br0AndDhcpsHosCfg_ID><Instance>
<ParaName>_InstID</ParaName><ParaValue>IGD.LD1</ParaValue>
<ParaName>ServerEnable</ParaName><ParaValue>1</ParaValue>
<ParaName>IPAddr</ParaName><ParaValue>192.168.1.1</ParaValue>
<ParaName>SubMask</ParaName><ParaValue>255.255.255.0</ParaValue>
<ParaName>MinAddress</ParaName><ParaValue>192.168.1.2</ParaValue>
<ParaName>MaxAddress</ParaName><ParaValue>192.168.1.254</ParaValue>
<ParaName>DNSServer1</ParaName><ParaValue>$dns1</ParaValue>
<ParaName>DNSServer2</ParaName><ParaValue>$dns2</ParaValue>
</Instance></OBJ_Br0AndDhcpsHosCfg_ID></ajax_response_xml_root>''');
              return;

            case 'qos_basic_m.lua':
              if (req.method == 'POST') {
                qosEnabled = form['Enable'] ?? qosEnabled;
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              sendText('''<ajax_response_xml_root><OBJ_QOSQB_ID><Instance>
<ParaName>_InstID</ParaName><ParaValue>IGD</ParaValue>
<ParaName>Enable</ParaName><ParaValue>$qosEnabled</ParaValue>
</Instance></OBJ_QOSQB_ID></ajax_response_xml_root>''');
              return;

            case 'qos_shaper_lua.lua':
              if (req.method == 'POST') {
                if (form['IF_ACTION'] == 'Delete') {
                  qosShapers.removeWhere((s) => s['_InstID'] == form['_InstID']);
                } else {
                  final id = (form['_InstID'] ?? '-1') == '-1'
                      ? 'IGD.SHP${DateTime.now().microsecondsSinceEpoch}'
                      : form['_InstID']!;
                  qosShapers.removeWhere((s) => s['_InstID'] == id);
                  qosShapers.add({
                    '_InstID': id,
                    'Enable': form['Enable'] ?? '1',
                    'Alias': form['Alias'] ?? '',
                    'Interface': form['Interface'] ?? 'WAN',
                    'ShapingRate': form['ShapingRate'] ?? '0',
                  });
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              final shpXml = qosShapers
                  .map((s) => '<Instance>'
                      '<ParaName>_InstID</ParaName><ParaValue>${s['_InstID']}</ParaValue>'
                      '<ParaName>Enable</ParaName><ParaValue>${s['Enable']}</ParaValue>'
                      '<ParaName>Alias</ParaName><ParaValue>${s['Alias']}</ParaValue>'
                      '<ParaName>Interface</ParaName><ParaValue>${s['Interface']}</ParaValue>'
                      '<ParaName>ShapingRate</ParaName><ParaValue>${s['ShapingRate']}</ParaValue>'
                      '</Instance>')
                  .join();
              sendText(
                  '<ajax_response_xml_root><OBJ_QOSSHAPER_CONF_ID>$shpXml</OBJ_QOSSHAPER_CONF_ID></ajax_response_xml_root>');
              return;

            case 'qos_speed_lua.lua':
              if (req.method == 'POST') {
                if (form['IF_ACTION'] == 'Delete') {
                  qosPolicers.removeWhere((p) => p['_InstID'] == form['_InstID']);
                } else {
                  final id = (form['_InstID'] ?? '-1') == '-1'
                      ? 'IGD.POL${DateTime.now().microsecondsSinceEpoch}'
                      : form['_InstID']!;
                  qosPolicers.removeWhere((p) => p['_InstID'] == id);
                  qosPolicers.add({
                    '_InstID': id,
                    'Enable': form['Enable'] ?? '1',
                    'Alias': form['Alias'] ?? '',
                    'CommittedRate': form['CommittedRate'] ?? '0',
                  });
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              final polXml = qosPolicers
                  .map((p) => '<Instance>'
                      '<ParaName>_InstID</ParaName><ParaValue>${p['_InstID']}</ParaValue>'
                      '<ParaName>Enable</ParaName><ParaValue>${p['Enable']}</ParaValue>'
                      '<ParaName>Alias</ParaName><ParaValue>${p['Alias']}</ParaValue>'
                      '<ParaName>CommittedRate</ParaName><ParaValue>${p['CommittedRate']}</ParaValue>'
                      '</Instance>')
                  .join();
              sendText(
                  '<ajax_response_xml_root><OBJ_QOSQP_ID>$polXml</OBJ_QOSQP_ID></ajax_response_xml_root>');
              return;

            case 'qos_type_lua.lua':
              if (req.method == 'POST') {
                if (form['IF_ACTION'] == 'Delete') {
                  qosClassRules.removeWhere((r) => r['_InstID'] == form['_InstID']);
                } else {
                  final id = (form['_InstID'] ?? '-1') == '-1'
                      ? 'IGD.QC${DateTime.now().microsecondsSinceEpoch}'
                      : form['_InstID']!;
                  qosClassRules.removeWhere((r) => r['_InstID'] == id);
                  qosClassRules.add({
                    '_InstID': id,
                    'Enable': form['Enable'] ?? '1',
                    'Alias': form['Alias'] ?? '',
                    'MACSrc': form['MACSrc'] ?? '',
                    'MACDest': form['MACDest'] ?? '',
                    'DscpMark': form['DscpMark'] ?? '-1',
                    'TrafficClass': form['TrafficClass'] ?? '',
                    'PolicerQueue': form['PolicerQueue'] ?? '',
                  });
                }
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              final qcXml = qosClassRules
                  .map((r) => '<Instance>'
                      '<ParaName>_InstID</ParaName><ParaValue>${r['_InstID']}</ParaValue>'
                      '<ParaName>Enable</ParaName><ParaValue>${r['Enable']}</ParaValue>'
                      '<ParaName>Alias</ParaName><ParaValue>${r['Alias']}</ParaValue>'
                      '<ParaName>MACSrc</ParaName><ParaValue>${r['MACSrc']}</ParaValue>'
                      '<ParaName>MACDest</ParaName><ParaValue>${r['MACDest']}</ParaValue>'
                      '<ParaName>DscpMark</ParaName><ParaValue>${r['DscpMark']}</ParaValue>'
                      '<ParaName>TrafficClass</ParaName><ParaValue>${r['TrafficClass']}</ParaValue>'
                      '<ParaName>PolicerQueue</ParaName><ParaValue>${r['PolicerQueue']}</ParaValue>'
                      '</Instance>')
                  .join();
              sendText(
                  '<ajax_response_xml_root><OBJ_QOSQC_ID>$qcXml</OBJ_QOSQC_ID></ajax_response_xml_root>');
              return;

            case 'qos_queue_lua.lua':
              if (req.method == 'POST') {
                qosScheduler = form['SchedulerAlgorithm'] ?? qosScheduler;
                sendText(
                    '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              sendText('''<ajax_response_xml_root><OBJ_QOSQQ_ID><Instance>
<ParaName>_InstID</ParaName><ParaValue>IGD.Q1</ParaValue>
<ParaName>Enable</ParaName><ParaValue>1</ParaValue>
<ParaName>SchedulerAlgorithm</ParaName><ParaValue>$qosScheduler</ParaValue>
</Instance></OBJ_QOSQQ_ID></ajax_response_xml_root>''');
              return;

            case 'devmgr_restartmgr_lua.lua':
              rebootCalled = true;
              sendText(
                  '<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
              return;
          }
        }

        req.response.statusCode = 404;
        req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('AutoRouterClient auto-detects ZTE ZXHN H1601P and runs full workflow',
        () async {
      final client = AutoRouterClient(useNativeTransport: false);
      addTearDown(client.dispose);

      await client.login(RouterCredentials(
        host: baseUrl,
        username: 'vodafone',
        password: 'kYR2hSSc',
        routerModel: RouterModel.auto,
      ));
      expect(sawTestCookie, isTrue);

      final snap = await client.fetchAll();
      expect(snap.info.model, 'ZTE ZXHN H1601P');
      expect(snap.info.serialNumber, 'ZTE9GAPT4L26070');
      expect(snap.dsl.isUp, isTrue);
      expect(snap.dsl.downCurrKbps, 71680);
      expect(snap.dsl.downSnrDb, closeTo(15.6, 0.01));
      expect(snap.dsl.downAttenuationDb, closeTo(8.4, 0.01));
      expect(snap.wan.connected, isTrue);
      expect(snap.wan.ipv4Address, '197.45.88.12');
      expect(snap.has5Ghz, isTrue);
      expect(snap.radio24Enabled, isTrue);
      expect(snap.radio5Enabled, isTrue);
      expect(snap.wifiNetworks.length, 2);
      expect(snap.wifi24?.ssid, 'Vodafone_VDSL');
      expect(snap.wifi5?.ssid, 'Vodafone_VDSL_5G');
      expect(snap.wifi5?.width, '80');
      expect(snap.wifi5?.channel, 36);
      expect(snap.devices.length, 2);
      final pixel = snap.devices.firstWhere((d) => d.hostname == 'Pixel-9-Pro');
      expect(pixel.band, '5');
      expect(pixel.downloadBytes, 2500000000);
      expect(pixel.uploadBytes, 300000000);
      expect(snap.devices.any((d) => d.hostname == 'PS5-LivingRoom' && d.band == 'lan'),
          isTrue);

      // 1. Switch to 5 GHz Only
      await client.setWifiBands(enable24: false, enable5: true);
      final snap5Only = await client.fetchAll();
      expect(snap5Only.radio24Enabled, isFalse);
      expect(snap5Only.radio5Enabled, isTrue);

      // 2. Limit Wi-Fi speed to 11 Mbps (802.11b)
      await client.updateWifiRadioAndSpeed(
        id: 'DEV.WIFI.AP1',
        speedRate: '11',
        channel: 0,
        width: '20',
        powerPct: 80,
      );
      final snapSlow = await client.fetchAll();
      expect(snapSlow.wifi24?.standard, 'b');
      expect(snapSlow.wifi24?.activeSpeedRate, '11');

      // 3. Block & unblock a device
      await client.setDeviceBlocked('11:22:33:44:55:66', true);
      final snapBlocked = await client.fetchAll();
      expect(
          snapBlocked.devices
              .firstWhere((d) => d.mac == '11:22:33:44:55:66')
              .blocked,
          isTrue);
      await client.setDeviceBlocked('11:22:33:44:55:66', false);
      final snapUnblocked = await client.fetchAll();
      expect(
          snapUnblocked.devices
              .firstWhere((d) => d.mac == '11:22:33:44:55:66')
              .blocked,
          isFalse);

      // 3b. Per-device band lock: 2.4G Only -> 5G Only -> Both (Auto)
      await client.setDeviceBandPreference(
        '11:22:33:44:55:66',
        DeviceBandPreference.only24,
      );
      expect(aclPolicies['DEV.WIFI.AP5'], 'Ban');
      final snapOnly24 = await client.fetchAll();
      final dev24 = snapOnly24.devices
          .firstWhere((d) => d.mac == '11:22:33:44:55:66');
      expect(dev24.blocked, isFalse);
      expect(dev24.bandPreference, DeviceBandPreference.only24);

      await client.setDeviceBandPreference(
        '11:22:33:44:55:66',
        DeviceBandPreference.only5,
      );
      expect(aclPolicies['DEV.WIFI.AP1'], 'Ban');
      final snapOnly5 = await client.fetchAll();
      final dev5 = snapOnly5.devices
          .firstWhere((d) => d.mac == '11:22:33:44:55:66');
      expect(dev5.blocked, isFalse);
      expect(dev5.bandPreference, DeviceBandPreference.only5);

      await client.setDeviceBandPreference(
        '11:22:33:44:55:66',
        DeviceBandPreference.auto,
      );
      final snapAuto = await client.fetchAll();
      final devAuto = snapAuto.devices
          .firstWhere((d) => d.mac == '11:22:33:44:55:66');
      expect(devAuto.blocked, isFalse);
      expect(devAuto.bandPreference, DeviceBandPreference.auto);

      // 3c. Full QoS Suite: Global cap, Per-device DL/UL/Priority, Gaming & Fair Share
      await client.setGlobalSpeedCap(20.0);
      await client.setDeviceQos(
        mac: '11:22:33:44:55:66',
        downloadMbps: 8.0,
        uploadMbps: 2.0,
        priority: DevicePriority.high,
      );
      await client.applyQosPresetMode(
        QosPresetMode.gaming,
        priorityMac: 'AA:BB:CC:11:22:33',
      );
      final snapQos = await client.fetchAll();
      expect(snapQos.qos.enabled, isTrue);
      expect(snapQos.qos.globalMaxMbps, closeTo(20.0, 0.1));
      expect(snapQos.qos.activeMode, QosPresetMode.gaming);
      expect(snapQos.qos.schedulerAlgorithm, 'SP');
      final pixelQos = snapQos.qos.ruleForMac('11:22:33:44:55:66');
      expect(pixelQos?.downloadLimitMbps, closeTo(8.0, 0.1));
      expect(pixelQos?.uploadLimitMbps, closeTo(2.0, 0.1));
      expect(pixelQos?.priority, DevicePriority.high);

      await client.applyQosPresetMode(
        QosPresetMode.fairShare,
        totalLineMbps: 20.0,
        onlineDeviceMacs: ['11:22:33:44:55:66', 'AA:BB:CC:11:22:33'],
      );
      final snapFair = await client.fetchAll();
      expect(snapFair.qos.activeMode, QosPresetMode.fairShare);
      expect(snapFair.qos.schedulerAlgorithm, 'WFQ');
      expect(
        snapFair.qos.ruleForMac('AA:BB:CC:11:22:33')?.downloadLimitMbps,
        closeTo(10.0, 0.1),
      );

      // 3d. Parental Controls (Per-device URL Blacklist + Bedtime + Global URL Filter)
      await client.saveParentalRule(const ParentalRule(
        name: 'Kids Study',
        mac: '11:22:33:44:55:66',
        mode: ParentalFilterMode.blacklistUrls,
        weekMask: 124,
        startHour: 16,
        startMin: 0,
        endHour: 20,
        endMin: 0,
        urls: ['tiktok.com', 'roblox.com'],
      ));
      await client.addGlobalBlockedUrl(name: 'TikTok', url: 'https://tiktok.com/feed');
      final snapParental = await client.fetchAll();
      expect(snapParental.parentalControls.rules.length, 1);
      final pRule = snapParental.parentalControls.rules.first;
      expect(pRule.name, 'Kids Study');
      expect(pRule.mode, ParentalFilterMode.blacklistUrls);
      expect(pRule.weekMask, 124);
      expect(pRule.urls, containsAll(['tiktok.com', 'roblox.com']));
      // URL-only blacklist rule must NOT mark the device as completely blocked from internet
      expect(
        snapParental.devices
            .firstWhere((d) => d.mac == '11:22:33:44:55:66')
            .blocked,
        isFalse,
      );
      expect(snapParental.parentalControls.globalBlockedUrls.length, 1);
      expect(snapParental.parentalControls.globalBlockedUrls.first.url, 'tiktok.com');

      await client.deleteParentalRule(pRule.id);
      await client.deleteGlobalBlockedUrl(
        snapParental.parentalControls.globalBlockedUrls.first.id,
      );
      final snapParentalCleared = await client.fetchAll();
      expect(snapParentalCleared.parentalControls.rules, isEmpty);
      expect(snapParentalCleared.parentalControls.globalBlockedUrls, isEmpty);

      // 4. Update DNS
      await client.updateDns(
        primaryDns: '1.1.1.1',
        secondaryDns: '1.0.0.1',
        useIspDefault: false,
      );
      final snapDns = await client.fetchAll();
      expect(snapDns.dns.primaryDns, '1.1.1.1');
      expect(snapDns.dns.secondaryDns, '1.0.0.1');

      // 5. Reboot
      await client.reboot();
      expect(rebootCalled, isTrue);
    });

    test('ZteH1601pClient rejects wrong password with badCredentials', () async {
      final client = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client.dispose);

      await expectLater(
        () => client.login(RouterCredentials(
          host: baseUrl,
          username: 'vodafone',
          password: 'wrong-password',
          routerModel: RouterModel.zteH1601p,
        )),
        throwsA(isA<RouterException>()
            .having((e) => e.code, 'code', RouterErrorCode.badCredentials)),
      );
    });

    test('ZteH1601pClient reports lockout when lockingTime > 0', () async {
      simulateLocked = true;
      final client = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client.dispose);

      await expectLater(
        () => client.login(RouterCredentials(
          host: baseUrl,
          username: 'vodafone',
          password: 'kYR2hSSc',
          routerModel: RouterModel.zteH1601p,
        )),
        throwsA(isA<RouterException>()
            .having((e) => e.code, 'code', RouterErrorCode.locked)
            .having((e) => e.waitSeconds, 'waitSeconds', 60)),
      );
    });

    test(
        'ZTE H188A (V2.1.1P9N3_VDF) dynamic menuView/Lua discovery reads Wi-Fi & devices and saves password, DNS & reboot with _sessionTmpToken',
        () async {
      final h188Server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => h188Server.close(force: true));
      final h188Url = 'http://127.0.0.1:${h188Server.port}';
      var h188LoggedIn = false;
      var updatedSsid = 'My&#32;Home&#45;2.4G';
      var updatedPass = 'Pass12345';
      var savedDns1 = '0.0.0.0';
      var savedDnsSource = '1';
      var h188Rebooted = false;
      var activeTmpToken = 'tmp001';
      var logoutTokenSent = '';

      h188Server.listen((HttpRequest req) async {
        final type = req.uri.queryParameters['_type'] ?? '';
        final tag = req.uri.queryParameters['_tag'] ?? '';
        final body = await utf8.decoder.bind(req).join();
        final form = Uri.splitQueryString(body);
        void send(String text) {
          req.response.statusCode = 200;
          req.response.write(text);
          req.response.close();
        }

        if (req.uri.path == '/' && type.isEmpty) {
          send(h188LoggedIn
              ? '<html><script>var _sessionTOKEN="h188tok"; var menuTree={"wlanConfig":{},"localNetStatus":{},"lanMgrIpv4":{},"rebootAndReset":{}};</script></html>'
              : '<html><input id="Frm_Username"/>ZXHN H188A</html>');
          return;
        }
        if (type == 'loginData' && tag == 'login_entry') {
          if (req.method == 'GET') {
            send('{"lockingTime":0,"sess_token":"h188tok"}');
          } else {
            h188LoggedIn = true;
            req.response.headers.add('Set-Cookie', 'SID=h188sid; Path=/');
            send('{"login_need_refresh":1,"sess_token":"h188tok"}');
          }
          return;
        }
        if (type == 'loginData' && tag == 'logout_entry') {
          logoutTokenSent = form['_sessionTOKEN'] ?? '';
          h188LoggedIn = false;
          send('{"login_need_refresh":1}');
          return;
        }
        if (type == 'loginData' && tag == 'login_token') {
          send('<ajax_response_xml_root>88991122</ajax_response_xml_root>');
          return;
        }
        if (type == 'menuView') {
          activeTmpToken = 'tmp_${tag}_ok';
          // Hex-escape token just like real ZTE V9+ firmware
          final hexTok = activeTmpToken.codeUnits
              .map((c) => '\\x${c.toRadixString(16).padLeft(2, '0')}')
              .join();
          if (tag == 'wlanBasic') {
            send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
            return;
          }
          if (tag == 'wlanConfig') {
            send('''<script>
              var _sessionTmpToken = "$hexTok";
              var a = "/?_type=menuData&_tag=wlan_wlanbasiconoff_lua.lua";
              var b = "/?_type=menuData&_tag=wlan_wlanssidconf_lua.lua";
              var c = "/?_type=menuData&_tag=wlan_wlanbasicadconf_lua.lua";
            </script>''');
            return;
          }
          if (tag == 'localNetStatus') {
            send('''<script>
              var _sessionTmpToken = "$hexTok";
              var w = "/?_type=menuData&_tag=accessdev_ssiddev_lua.lua";
              var l = "/?_type=menuData&_tag=accessdev_landevs_lua.lua";
            </script>''');
            return;
          }
          if (tag == 'lanMgrIpv4') {
            send('''<script>
              var _sessionTmpToken = "$hexTok";
              var d = "/?_type=menuData&_tag=Localnet_LanMgrIpv4_DHCPBasicCfg_lua.lua";
            </script>''');
            return;
          }
          if (tag == 'rebootAndReset') {
            send('''<script>
              var _sessionTmpToken = "$hexTok";
              var r = "/?_type=menuData&_tag=devmgr_restartmgr_lua.lua";
            </script>''');
            return;
          }
          send('<html><script>var _sessionTmpToken="$hexTok";</script></html>');
          return;
        }
        if (type == 'menuData') {
          // Enforce real ZTE V9+ rule: every POST must carry fresh _sessionTmpToken
          if (req.method == 'POST' && form['_sessionTOKEN'] != activeTmpToken) {
            send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
            return;
          }
          switch (tag) {
            case 'devmgr_statusmgr_lua.lua':
              send('''<ajax_response_xml_root><OBJ_DEVINFO_ID><Instance>
                <ParaName>ModelName</ParaName><ParaValue>H188A</ParaValue>
                <ParaName>SoftwareVer</ParaName><ParaValue>V2.1.1P9N3_VDF</ParaValue>
              </Instance></OBJ_DEVINFO_ID></ajax_response_xml_root>''');
              return;
            case 'wlan_wlanbasiconoff_lua.lua':
              send('''<ajax_response_xml_root><OBJ_WLANCONFIGDRV_ID>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD1</ParaValue><ParaName>Band</ParaName><ParaValue>2.4GHz</ParaValue><ParaName>RadioStatus</ParaName><ParaValue>1</ParaValue></Instance>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD2</ParaValue><ParaName>Band</ParaName><ParaValue>5GHz</ParaValue><ParaName>RadioStatus</ParaName><ParaValue>1</ParaValue></Instance>
              </OBJ_WLANCONFIGDRV_ID></ajax_response_xml_root>''');
              return;
            case 'wlan_wlanssidconf_lua.lua':
              if (req.method == 'POST') {
                updatedSsid = form['ESSID'] ?? updatedSsid;
                if ((form['KeyPassphrase'] ?? '').isNotEmpty) {
                  updatedPass = form['KeyPassphrase']!;
                }
                send('<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              send('''<ajax_response_xml_root><OBJ_WLANAP_ID>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP1</ParaValue><ParaName>Enable</ParaName><ParaValue>1</ParaValue><ParaName>ESSID</ParaName><ParaValue>$updatedSsid</ParaValue></Instance>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP2</ParaValue><ParaName>Enable</ParaName><ParaValue>0</ParaValue><ParaName>ESSID</ParaName><ParaValue>Disabled_Ghost_SSID2</ParaValue></Instance>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP5</ParaValue><ParaName>Enable</ParaName><ParaValue>1</ParaValue><ParaName>ESSID</ParaName><ParaValue>Vodafone_H188A_5G</ParaValue></Instance>
              </OBJ_WLANAP_ID><OBJ_WLANPSK_ID>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP1.PSK1</ParaValue><ParaName>KeyPassphrase</ParaName><ParaValue>$updatedPass</ParaValue></Instance>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP2.PSK1</ParaValue><ParaName>KeyPassphrase</ParaName><ParaValue>ghost</ParaValue></Instance>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP5.PSK1</ParaValue><ParaName>KeyPassphrase</ParaName><ParaValue>Pass12345</ParaValue></Instance>
              </OBJ_WLANPSK_ID></ajax_response_xml_root>''');
              return;
            case 'wlan_wlanbasicadconf_lua.lua':
              send('''<ajax_response_xml_root><OBJ_WLANSETTING_ID>
                <Instance><ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD1</ParaValue><ParaName>Band</ParaName><ParaValue>2.4GHz</ParaValue><ParaName>AutoChannelEnabled</ParaName><ParaValue>1</ParaValue><ParaName>TxPower</ParaName><ParaValue>100%</ParaValue></Instance>
              </OBJ_WLANSETTING_ID></ajax_response_xml_root>''');
              return;
            case 'accessdev_ssiddev_lua.lua':
              send('''<ajax_response_xml_root><OBJ_ACCESSDEV_ID>
                <Instance><ParaName>MACAddress</ParaName><ParaValue>AA:11:22:33:44:55</ParaValue><ParaName>IPAddress</ParaName><ParaValue>192.168.1.12</ParaValue><ParaName>HostName</ParaName><ParaValue>Sherif-Phone</ParaValue><ParaName>AliasName</ParaName><ParaValue>SSID5</ParaValue></Instance>
              </OBJ_ACCESSDEV_ID></ajax_response_xml_root>''');
              return;
            case 'accessdev_landevs_lua.lua':
              send('''<ajax_response_xml_root><OBJ_ACCESSDEV_ID>
                <Instance><ParaName>MACAddress</ParaName><ParaValue>BB:22:33:44:55:66</ParaValue><ParaName>IPAddress</ParaName><ParaValue>192.168.1.25</ParaValue><ParaName>HostName</ParaName><ParaValue>Desktop-PC</ParaValue><ParaName>Port</ParaName><ParaValue>LAN1</ParaValue></Instance>
              </OBJ_ACCESSDEV_ID></ajax_response_xml_root>''');
              return;
            case 'Localnet_LanMgrIpv4_DHCPBasicCfg_lua.lua':
              if (req.method == 'POST') {
                savedDnsSource = form['DnsServerSource'] ?? '';
                savedDns1 = form['DNSServer1'] ?? '';
                send('<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              send('''<ajax_response_xml_root><OBJ_Br0AndDhcpsHosCfg_ID><Instance>
                <ParaName>_InstID</ParaName><ParaValue>IGD.LD1</ParaValue>
                <ParaName>ServerEnable</ParaName><ParaValue>1</ParaValue>
                <ParaName>IPAddr</ParaName><ParaValue>192.168.1.1</ParaValue>
                <ParaName>SubMask</ParaName><ParaValue>255.255.255.0</ParaValue>
                <ParaName>MinAddress</ParaName><ParaValue>192.168.1.2</ParaValue>
                <ParaName>MaxAddress</ParaName><ParaValue>192.168.1.254</ParaValue>
                <ParaName>LeaseTime</ParaName><ParaValue>86400</ParaValue>
                <ParaName>DnsServerSource</ParaName><ParaValue>$savedDnsSource</ParaValue>
                <ParaName>DNSServer1</ParaName><ParaValue>$savedDns1</ParaValue>
                <ParaName>DNSServer2</ParaName><ParaValue>0.0.0.0</ParaValue>
              </Instance></OBJ_Br0AndDhcpsHosCfg_ID></ajax_response_xml_root>''');
              return;
            case 'devmgr_restartmgr_lua.lua':
              if (req.method == 'POST' && form['IF_ACTION'] == 'Restart') {
                h188Rebooted = true;
                send('<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
                return;
              }
              send('<ajax_response_xml_root><IF_ERRORSTR>FAIL</IF_ERRORSTR></ajax_response_xml_root>');
              return;
            default:
              send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
              return;
          }
        }
        send('');
      });

      final client = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client.dispose);
      await client.login(RouterCredentials(
        host: h188Url,
        username: 'vodafone',
        password: 'secret',
      ));
      final snap = await client.fetchAll();
      expect(snap.info.model, 'ZTE H188A');
      expect(snap.info.softwareVersion, 'V2.1.1P9N3_VDF');
      // Disabled ghost AP2 must be hidden; numeric entities decoded cleanly
      expect(snap.wifiNetworks.length, 2);
      expect(snap.wifiNetworks.first.ssid, 'My Home-2.4G');
      expect(snap.devices.length, 2);
      expect(snap.devices.any((d) => d.hostname == 'Sherif-Phone' && d.band == '5'), isTrue);
      expect(snap.devices.any((d) => d.hostname == 'Desktop-PC' && d.band == 'lan'), isTrue);

      // Save SSID + Password using fresh _sessionTmpToken
      await client.updateWifiSsid(
        id: 'DEV.WIFI.AP1',
        ssid: 'H188A_NewName',
        hidden: false,
        security: 'WPAand11i',
        isolate: false,
        newPassword: 'NewStrongPass99',
      );
      expect(updatedSsid, 'H188A_NewName');
      expect(updatedPass, 'NewStrongPass99');

      // Save custom DNS (DnsServerSource=0 for manual DNS on ZTE V9+)
      await client.updateDns(
        primaryDns: '1.1.1.1',
        secondaryDns: '1.0.0.1',
        useIspDefault: false,
      );
      expect(savedDnsSource, '0');
      expect(savedDns1, '1.1.1.1');

      // Logout while active must send the fresh _sessionTmpToken (not stale login _sessionToken)
      await client.logout();
      expect(logoutTokenSent, 'tmp_lanMgrIpv4_ok');

      // Re-login and reboot via rebootAndReset + fresh _sessionTmpToken
      await client.login(RouterCredentials(
        host: h188Url,
        username: 'vodafone',
        password: 'secret',
      ));
      await client.reboot();
      expect(h188Rebooted, isTrue);
    });

    test(
        'ZTE legacy GCH router (H168N V3.1) supports salted SHA-256 login, real SSID scraping, and devrestart reboot',
        () async {
      final legacyServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => legacyServer.close(force: true));
      final legacyUrl = 'http://127.0.0.1:${legacyServer.port}';
      const randSalt = '98765432';
      final expectedHash =
          sha256.convert(utf8.encode('myPass123$randSalt')).toString();
      var loggedIn = false;
      var rebootPosted = false;

      legacyServer.listen((HttpRequest req) async {
        final body = await utf8.decoder.bind(req).join();
        final form = Uri.splitQueryString(body);
        void send(String text) {
          req.response.statusCode = 200;
          req.response.write(text);
          req.response.close();
        }

        if (req.uri.path == '/') {
          if (req.method == 'POST') {
            if (form['Username'] == 'admin' &&
                form['Password'] == expectedHash &&
                form['Frm_Logintoken'] == '42') {
              loggedIn = true;
              req.response.headers.add('Set-Cookie', 'SID=legacysid; Path=/');
              send('<html><body>Welcome to ZXHN H168N V3.1</body></html>');
            } else {
              send('<html><body>login_error</body></html>');
            }
            return;
          }
          send(
            '<html><input id="Frm_Username"/>'
            '<input name="Frm_Logintoken" value="42"/>'
            '<input name="Frm_Loginchecktoken" value="$randSalt"/>'
            '</html>',
          );
          return;
        }

        if (req.uri.path == '/status_wlan_info_t.gch') {
          send('<html><td>SSID Name</td><td>WE_Home_H168N</td></html>');
          return;
        }
        if (req.uri.path == '/lan_dev_info_t.gch') {
          send('<html><tr><td>192.168.1.15</td><td>AA:BB:CC:DD:EE:01</td></tr></html>');
          return;
        }
        if (req.uri.path == '/getpage.gch' &&
            req.uri.queryParameters['nextpage'] == 'manager_dev_conf_t.gch') {
          if (req.method == 'POST') {
            if (form['IF_ACTION'] == 'devrestart' &&
                form['_SESSION_TOKEN'] == 'legacy_tok_77') {
              rebootPosted = true;
            }
            send('<html>Restarting...</html>');
            return;
          }
          send('<script>var _SESSION_TOKEN = "legacy_tok_77";</script>');
          return;
        }
        send('<html>Software Version: V3.1.0T1_EG</html>');
      });

      final spec = RouterCatalog.byId('zte_h168n_v31')!;
      final client = UniversalRouterClient(
        spec: spec,
        useNativeTransport: false,
      );
      addTearDown(client.dispose);

      await client.login(RouterCredentials(
        host: legacyUrl,
        username: 'admin',
        password: 'myPass123',
      ));
      expect(loggedIn, isTrue);

      final snap = await client.fetchAll();
      expect(snap.wifiNetworks.first.ssid, 'WE_Home_H168N');
      expect(snap.devices.length, 1);
      expect(snap.devices.first.mac, 'AA:BB:CC:DD:EE:01');

      await client.reboot();
      expect(rebootPosted, isTrue);
    });

    test(
        'ZteH1601pClient short-circuits 404 menuViews, caches missing views, protects SID_HTTPS_, and falls back to login_entry sess_token on POST',
        () async {
      final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => srv.close(force: true));
      final url = 'http://127.0.0.1:${srv.port}';
      var loggedIn = false;
      var qosMenuViewHits = 0;
      var qosMenuDataHits = 0;
      var rebootedWithSessTok = false;
      const freshSessTok = 'fresh_entry_sess_999';

      srv.listen((HttpRequest req) async {
        final type = req.uri.queryParameters['_type'] ?? '';
        final tag = req.uri.queryParameters['_tag'] ?? '';
        final body = await utf8.decoder.bind(req).join();
        final form = Uri.splitQueryString(body);
        final cookieHdr = req.headers.value('cookie') ?? '';
        void send(String text) {
          req.response.statusCode = 200;
          req.response.write(text);
          req.response.close();
        }

        if (req.uri.path == '/' && type.isEmpty) {
          send(loggedIn
              ? '<html><script>var _sessionTOKEN="init_tok"; var menuTreeObj={statusMgr:{},rebootAndReset:{}};</script></html>'
              : '<html><input id="Frm_Username"/>ZXHN H188A</html>');
          return;
        }
        if (type == 'loginData' && tag == 'login_entry') {
          if (req.method == 'GET') {
            send('{"lockingTime":0,"sess_token":"$freshSessTok"}');
          } else {
            loggedIn = true;
            // Emit valid SID_HTTPS_ followed by a Max-Age=0 delete header to verify cookie protection
            req.response.headers.add('Set-Cookie', 'SID_HTTPS_=valid_sid_123; Path=/; HttpOnly');
            req.response.headers.add('Set-Cookie', 'SID_HTTPS_=; Max-Age=0; Path=/');
            send('{"login_need_refresh":1,"sess_token":"$freshSessTok"}');
          }
          return;
        }
        if (type == 'loginData' && tag == 'login_token') {
          send('<ajax_response_xml_root>55443322</ajax_response_xml_root>');
          return;
        }
        if (!cookieHdr.contains('SID_HTTPS_=valid_sid_123')) {
          send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
          return;
        }
        if (type == 'menuView') {
          if (tag == 'qosBasic' || tag.startsWith('qos')) {
            qosMenuViewHits++;
            send('<html><head><title>404 Not Found</title><script>var t = document.getElementById("tipLayer");</script></head></html>');
            return;
          }
          if (tag == 'statusMgr') {
            send('<script>var _sessionTmpToken="tmp_status";</script>');
            return;
          }
          if (tag == 'rebootAndReset') {
            send('<script>var _sessionTmpToken="tmp_reboot_rejected"; var r="/?_type=menuData&_tag=devmgr_restartmgr_lua.lua";</script>');
            return;
          }
          send('<html><head><title>404 Not Found</title><script>var t = document.getElementById("tipLayer");</script></head></html>');
          return;
        }
        if (type == 'menuData') {
          if (tag.startsWith('qos_')) {
            qosMenuDataHits++;
            send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
            return;
          }
          if (tag == 'devmgr_statusmgr_lua.lua') {
            send('<ajax_response_xml_root><OBJ_DEVINFO_ID><Instance><ParaName>ModelName</ParaName><ParaValue>H188A</ParaValue><ParaName>SoftwareVer</ParaName><ParaValue>V2.1.1P9N3_VDF</ParaValue></Instance></OBJ_DEVINFO_ID></ajax_response_xml_root>');
            return;
          }
          if (tag == 'devmgr_restartmgr_lua.lua' && req.method == 'POST') {
            // Reject _sessionTmpToken and require fresh login_entry sess_token
            if (form['_sessionTOKEN'] == freshSessTok) {
              rebootedWithSessTok = true;
              send('<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
            } else {
              send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
            }
            return;
          }
          send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
          return;
        }
        send('');
      });

      final client = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client.dispose);
      await client.login(RouterCredentials(
        host: url,
        username: 'vodafone',
        password: 'secret',
      ));

      final snap1 = await client.fetchAll();
      expect(snap1.info.model, 'ZTE H188A');
      // 404 qos* views must NEVER fire subsequent qos_* menuData requests!
      expect(qosMenuDataHits, 0);
      final hitsAfterFirst = qosMenuViewHits;
      expect(hitsAfterFirst, greaterThan(0));

      // Second fetchAll() must skip cached 404 views completely
      await client.fetchAll();
      expect(qosMenuViewHits, hitsAfterFirst);
      expect(qosMenuDataHits, 0);

      // Reboot falls back from rejected _sessionTmpToken to fresh login_entry sess_token
      await client.reboot();
      expect(rebootedWithSessTok, isTrue);
    });

    test('ZTE login auto-preempts conflicting session (login_preempt) and loads data', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = 'http://127.0.0.1:${server.port}';

      var stage = 'logged_out';
      var preemptedSid = '';

      server.listen((req) async {
        final q = req.uri.queryParameters;
        final type = q['_type'] ?? '';
        final tag = q['_tag'] ?? '';
        final rawBody = await utf8.decoder.bind(req).join();
        final form = rawBody.isNotEmpty
            ? Uri.splitQueryString(rawBody)
            : <String, String>{};
        void send(String body) {
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.text
            ..write(body);
          req.response.close();
        }

        if (type.isEmpty) {
          if (stage == 'preempt') {
            send('<html><head><title>ZXHN H1601P</title></head><body>'
                '<div id="loginWrapper"><span id="login_warn_span">Another user is configuring the device!</span>'
                '<input type="radio" name="preempt_sessid" value=abc123def4567890abc123def4567890 checked/>'
                '<input type="button" id="Btn_apply" value="OK"/></div></body></html>');
            return;
          }
          if (stage == 'logined') {
            send('<html><head><title>ZXHN H1601P</title></head><body>'
                '<script>var _sessionTmpToken="tok_live";</script><div id="mmHome"></div></body></html>');
            return;
          }
          send('<html><head><title>ZXHN H1601P</title></head><body>Login</body></html>');
          return;
        }
        if (type == 'loginData' && tag == 'login_entry') {
          if (req.method == 'POST') {
            stage = 'preempt';
            req.response.headers.add('Set-Cookie', 'SID=${'b' * 64}; Path=/');
            send(jsonEncode({'login_need_refresh': true, 'sess_token': 'sess_tok_2', 'loginErrType': ''}));
            return;
          }
          send(jsonEncode({'lockingTime': 0, 'sess_token': 'sess_tok_1', 'loginErrMsg': ''}));
          return;
        }
        if (type == 'loginData' && tag == 'login_token') {
          send('<ajax_response_xml_root>88776655</ajax_response_xml_root>');
          return;
        }
        if (type == 'loginData' && tag == 'login_preempt' && req.method == 'POST') {
          preemptedSid = form['preempt_sessid'] ?? '';
          if (form['action'] == 'preempt' && preemptedSid.isNotEmpty) {
            stage = 'logined';
            send(jsonEncode({'login_need_refresh': true}));
            return;
          }
          send(jsonEncode({'login_need_refresh': false}));
          return;
        }
        if (stage != 'logined') {
          if (type == 'menuView') {
            send('<html><head><title>404 Not Found</title><script>var t = document.getElementById("tipLayer");</script></head></html>');
          } else {
            send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
          }
          return;
        }
        if (type == 'menuView') {
          send('<html><script>var _sessionTmpToken="tok_live";</script></html>');
          return;
        }
        if (type == 'menuData' && tag == 'devmgr_statusmgr_lua.lua') {
          send('<ajax_response_xml_root><OBJ_DEVINFO_ID><Instance>'
              '<ParaName>ModelName</ParaName><ParaValue>ZXHN H1601P</ParaValue>'
              '<ParaName>SoftwareVer</ParaName><ParaValue>V9.0.2P2_VDF</ParaValue>'
              '</Instance></OBJ_DEVINFO_ID></ajax_response_xml_root>');
          return;
        }
        send('<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
      });

      final client = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client.dispose);
      await client.login(RouterCredentials(host: url, username: 'vodafone', password: 'secret'));
      expect(preemptedSid, 'abc123def4567890abc123def4567890');
      final snap = await client.fetchAll();
      expect(snap.info.model, contains('H1601P'));
    });

    test('ZTE login skips optional chpwd (changepwd_cancel) and surfaces mandatory chpwd', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = 'http://127.0.0.1:${server.port}';

      var mandatory = false;
      var stage = 'logged_out';
      var skippedChpwd = false;

      server.listen((req) async {
        final q = req.uri.queryParameters;
        final type = q['_type'] ?? '';
        final tag = q['_tag'] ?? '';
        final rawBody = await utf8.decoder.bind(req).join();
        final form = rawBody.isNotEmpty
            ? Uri.splitQueryString(rawBody)
            : <String, String>{};
        void send(String body) {
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.text
            ..write(body);
          req.response.close();
        }

        if (type.isEmpty) {
          if (stage == 'chpwd') {
            final cancelHtml = mandatory
                ? ''
                : '<input type="button" id="Btn_cancel" value="Cancel"/>';
            send('<html><head><title>ZXHN H1601P</title></head><body>'
                '<form id="fLogin"><input type="hidden" id="_sessionTOKEN" value="chpwd_tok"/>'
                '<input id="NewPassword" type="password"/></form>'
                '$cancelHtml<input type="button" id="Btn_apply" value="Apply"/>'
                '<script>\$.post("/?_type=loginData&_tag=login_changepwd");</script></body></html>');
            return;
          }
          send('<html><head><title>ZXHN H1601P</title></head><body><div id="mmHome"></div></body></html>');
          return;
        }
        if (type == 'loginData' && tag == 'login_entry') {
          if (req.method == 'POST') {
            stage = 'chpwd';
            req.response.headers.add('Set-Cookie', 'SID=${'c' * 64}; Path=/');
            send(jsonEncode({'login_need_refresh': true, 'sess_token': 'sess_2', 'loginErrType': ''}));
            return;
          }
          send(jsonEncode({'lockingTime': 0, 'sess_token': 'sess_1', 'loginErrMsg': ''}));
          return;
        }
        if (type == 'loginData' && tag == 'login_token') {
          send('<ajax_response_xml_root>11223344</ajax_response_xml_root>');
          return;
        }
        if (type == 'loginData' && tag == 'login_changepwd' && req.method == 'POST') {
          if (form['action'] == 'changepwd_cancel') {
            skippedChpwd = true;
            stage = 'logined';
            send(jsonEncode({'login_need_refresh': true}));
            return;
          }
          send(jsonEncode({'login_need_refresh': false}));
          return;
        }
        if (stage != 'logined') {
          send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
          return;
        }
        if (type == 'menuView') {
          send('<html><script>var _sessionTmpToken="tok_ok";</script></html>');
          return;
        }
        send('<ajax_response_xml_root><OBJ_DEVINFO_ID><Instance>'
            '<ParaName>ModelName</ParaName><ParaValue>ZXHN H1601P</ParaValue>'
            '</Instance></OBJ_DEVINFO_ID></ajax_response_xml_root>');
      });

      final client1 = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client1.dispose);
      await client1.login(RouterCredentials(host: url, username: 'vodafone', password: 'secret'));
      expect(skippedChpwd, isTrue);

      // Now test mandatory password change (no Btn_cancel)
      mandatory = true;
      stage = 'logged_out';
      final client2 = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client2.dispose);
      await expectLater(
        () => client2.login(RouterCredentials(host: url, username: 'vodafone', password: 'secret')),
        throwsA(isA<RouterException>().having((e) => e.code, 'code', RouterErrorCode.rejected)),
      );
    });

    test('ZTE H1601P V9 CBI qos_basic_m.lua Smart Modes + wlan_basicadconf RF discovery', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = 'http://127.0.0.1:${server.port}';

      var qosEnable = '0';
      var qosDscp = '-1';
      var qosVlan = '-1';
      Map<String, String> lastQosPost = {};

      server.listen((req) async {
        final q = req.uri.queryParameters;
        final type = q['_type'] ?? '';
        final tag = q['_tag'] ?? '';
        final rawBody = await utf8.decoder.bind(req).join();
        final form = rawBody.isNotEmpty
            ? Uri.splitQueryString(rawBody)
            : <String, String>{};
        void send(String body) {
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.text
            ..write(body);
          req.response.close();
        }

        if (type.isEmpty) {
          send('<html><head><title>H1601P V9</title></head><body><div id="mmHome"></div></body></html>');
          return;
        }
        if (type == 'loginData' && tag == 'login_entry') {
          if (req.method == 'POST') {
            req.response.headers.add('Set-Cookie', 'SID=${'d' * 64}; Path=/');
            send(jsonEncode({'login_need_refresh': true, 'sess_token': 'st_h1601p'}));
            return;
          }
          send(jsonEncode({'lockingTime': 0, 'sess_token': 'st_init', 'loginErrMsg': ''}));
          return;
        }
        if (type == 'loginData' && tag == 'login_token') {
          send('<ajax_response_xml_root>55443322</ajax_response_xml_root>');
          return;
        }
        if (type == 'menuView') {
          if (tag == 'wlanBasic') {
            send('<html><script>var _sessionTmpToken="tok_w"; '
                'var a="wlan_basiconoff_lua.lua", b="wlan_basicadconf_lua.lua", c="wlan_sssidconf_lua.lua";</script></html>');
            return;
          }
          if (tag == 'statusMgr' || tag == 'qosBasic') {
            send('<html><script>var _sessionTmpToken="tok_q";</script></html>');
            return;
          }
          send('<html><head><title>404 Not Found</title><script>var t = document.getElementById("tipLayer");</script></head></html>');
          return;
        }
        if (type == 'menuData') {
          if (tag == 'devmgr_statusmgr_lua.lua') {
            send('<ajax_response_xml_root><OBJ_DEVINFO_ID><Instance>'
                '<ParaName>ModelName</ParaName><ParaValue>H1601P V9</ParaValue>'
                '</Instance></OBJ_DEVINFO_ID></ajax_response_xml_root>');
            return;
          }
          if (tag == 'wlan_basiconoff_lua.lua') {
            send('<ajax_response_xml_root><OBJ_WLANSETTING_ID><Instance>'
                '<ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD1</ParaValue>'
                '<ParaName>RadioStatus</ParaName><ParaValue>1</ParaValue>'
                '</Instance></OBJ_WLANSETTING_ID></ajax_response_xml_root>');
            return;
          }
          if (tag == 'wlan_basicadconf_lua.lua') {
            send('<ajax_response_xml_root><OBJ_WLANSETTING_ID><Instance>'
                '<ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.RD1</ParaValue>'
                '<ParaName>Band</ParaName><ParaValue>2.4GHz</ParaValue>'
                '<ParaName>AutoChannelEnabled</ParaName><ParaValue>0</ParaValue>'
                '<ParaName>Channel</ParaName><ParaValue>6</ParaValue>'
                '<ParaName>TxPower</ParaName><ParaValue>80%</ParaValue>'
                '</Instance></OBJ_WLANSETTING_ID></ajax_response_xml_root>');
            return;
          }
          if (tag == 'wlan_sssidconf_lua.lua') {
            send('<ajax_response_xml_root><OBJ_WLANAP_ID><Instance>'
                '<ParaName>_InstID</ParaName><ParaValue>DEV.WIFI.AP1</ParaValue>'
                '<ParaName>Enable</ParaName><ParaValue>1</ParaValue>'
                '<ParaName>ESSID</ParaName><ParaValue>Vodafone_VDSL</ParaValue>'
                '</Instance></OBJ_WLANAP_ID></ajax_response_xml_root>');
            return;
          }
          if (tag == 'qos_basic_m.lua') {
            if (req.method == 'POST') {
              lastQosPost = Map.from(form);
              qosEnable = form['OBJ_QOSQB_ID.Enable'] ?? qosEnable;
              qosDscp = form['OBJ_QOSQB_ID.DefaultDSCPMark'] ?? qosDscp;
              qosVlan = form['OBJ_QOSQB_ID.DefaultVlanprioMark'] ?? qosVlan;
              send('<ajax_response_xml_root><IF_ERRORSTR>SUCC</IF_ERRORSTR></ajax_response_xml_root>');
              return;
            }
            send('<ajax_response_xml_root><OBJ_QOSQB_ID><Instance>'
                '<ParaName>OBJ_QOSQB_ID._OBJ_InstID</ParaName><ParaValue>IGD</ParaValue>'
                '<ParaName>OBJ_QOSQB_ID.Enable</ParaName><ParaValue>$qosEnable</ParaValue>'
                '<ParaName>OBJ_QOSQB_ID.DefaultDSCPMark</ParaName><ParaValue>$qosDscp</ParaValue>'
                '<ParaName>OBJ_QOSQB_ID.DefaultVlanprioMark</ParaName><ParaValue>$qosVlan</ParaValue>'
                '</Instance></OBJ_QOSQB_ID></ajax_response_xml_root>');
            return;
          }
          send('<ajax_response_xml_root><IF_ERRORSTR>SessionTimeout</IF_ERRORSTR></ajax_response_xml_root>');
          return;
        }
        send('');
      });

      final client = ZteH1601pClient(useNativeTransport: false);
      addTearDown(client.dispose);
      await client.login(RouterCredentials(host: url, username: 'vodafone', password: 'secret'));

      final snap1 = await client.fetchAll();
      expect(snap1.wifiNetworks.first.channel, 6);
      expect(snap1.wifiNetworks.first.powerPct, 80);
      expect(snap1.qos.supported, isTrue);
      expect(snap1.qos.enabled, isFalse);

      // Gaming mode should work cleanly via CBI qos_basic_m.lua even when qosType is 404!
      await client.applyQosPresetMode(QosPresetMode.gaming);
      expect(lastQosPost['OBJ_QOSQB_ID._OBJ_InstID'], 'IGD');
      expect(lastQosPost['OBJ_QOSQB_ID.Enable'], '1');
      expect(lastQosPost['OBJ_QOSQB_ID.DefaultDSCPMark'], '46');

      final snap2 = await client.fetchAll();
      expect(snap2.qos.enabled, isTrue);
      expect(snap2.qos.activeMode, QosPresetMode.gaming);

      // Global speed cap should cleanly report unsupported (NOT SessionTimeout)
      await expectLater(
        () => client.setGlobalSpeedCap(10),
        throwsA(isA<RouterException>().having((e) => e.code, 'code', RouterErrorCode.unsupported)),
      );
    });
  });
}
