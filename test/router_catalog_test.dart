import 'dart:convert';
import 'dart:io';

import 'package:dg8045_controller/models/router_catalog.dart';
import 'package:dg8045_controller/models/router_models.dart';
import 'package:dg8045_controller/services/auto_router_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RouterCatalog completeness', () {
    test('contains all 63 requested router models across 12 brands with unique IDs', () {
      expect(RouterCatalog.all.length, 63);
      expect(RouterCatalog.brands.length, 12);

      final ids = RouterCatalog.all.map((m) => m.id).toSet();
      expect(ids.length, 63);

      const requiredModels = [
        'ZTE ZXHN H1601P',
        'ZTE ZXV10 W300',
        'ZTE ZXHN H108N',
        'ZTE ZXHN H108N V2.5',
        'ZTE ZXHN H168N V3.1',
        'ZTE ZXHN H168N V3.5',
        'ZTE ZXHN H188A',
        'ZTE ZXHN H188A V2',
        'ZTE ZXHN H188A V2.1',
        'ZTE ZXHN H188A V6',
        'ZTE ZXHN H299N',
        'ZTE ZXHN F660',
        'ZTE ZXHN F670L',
        'ZTE ZXHN F680',
        'Huawei HG520b',
        'Huawei HG520c',
        'Huawei HG530',
        'Huawei HG531 V1',
        'Huawei HG531s V1',
        'Huawei HG532e',
        'Huawei HG532n',
        'Huawei HG630 V2',
        'Huawei HG633',
        'Huawei HG658 V2',
        'Huawei EchoLife DG8045',
        'Huawei DN8245V',
        'Huawei DN8245V-56',
        'Huawei DG8245X6',
        'Huawei EchoLife HG8145V5',
        'Huawei EchoLife HG8145X6-10',
        'Huawei EchoLife HG8245H',
        'Huawei EchoLife HG8245H5',
        'Huawei EchoLife HG8245V5',
        'Zyxel P-660HNU-T1',
        'Zyxel VMG3625-T20A',
        'Zyxel VMG3625-T50B',
        'Zyxel DX3301-T0',
        'TP-Link Archer AX72',
        'TP-Link TD-W8901N',
        'TP-Link TD-W8951ND',
        'TP-Link TD-W8961N',
        'TP-Link TD-W9950',
        'TP-Link TD-W9960',
        'TP-Link VN020-F3',
        'D-Link Etisalat 4Q2T',
        'D-Link DSL-224',
        'D-Link DSL-245GE',
        'D-Link DSL-2640U',
        'D-Link DSL-2730U',
        'D-Link DSL-2740U',
        'D-Link DSL-2750U',
        'D-Link DSL-2790U',
        'Nokia G-140W-C',
        'Nokia G-240W-C',
        'Nokia G-1425G',
        'FiberHome HG6145D2',
        'FiberHome AN5506-02FG',
        'Tianyi TG7161U ONT',
        'Greenpacket IL-410TD-A',
        'Thomson TG585 v7',
        'Thomson TG585 v8',
        'Technicolor TG582n',
        'BeWan iBox',
      ];

      final catalogNames = RouterCatalog.all.map((m) => m.fullName).toSet();
      for (final name in requiredModels) {
        expect(catalogNames.contains(name), isTrue, reason: 'Missing $name');
      }
    });

    test('filter narrows by brand and query', () {
      expect(RouterCatalog.filter(brand: 'Nokia').length, 3);
      expect(RouterCatalog.filter(brand: 'D-Link').length, 8);
      expect(RouterCatalog.filter(query: 'VMG3625').length, 2);
      expect(RouterCatalog.filter(query: 'BeWan').first.id, 'bewan_ibox');
    });
  });

  group('AutoRouterClient multi-vendor routing (Zyxel DAL JSON)', () {
    late HttpServer server;
    late String baseUrl;
    var rebooted = false;

    setUp(() async {
      rebooted = false;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://127.0.0.1:${server.port}';
      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        if (req.uri.path == '/UserLogin' && req.method == 'POST') {
          final json = jsonDecode(body) as Map<String, dynamic>;
          final ok = json['Input_Account'] == 'admin' &&
              json['Input_Passwd'] == base64Encode(utf8.encode('secret123'));
          req.response.statusCode = 200;
          req.response.write(jsonEncode(
            ok
                ? {'result': 'ZCFG_SUCCESS', 'sessionkey': '998877'}
                : {'result': 'ZCFG_AUTH_FAIL'},
          ));
          await req.response.close();
          return;
        }
        if (req.uri.path == '/cgi-bin/DAL') {
          final oid = req.uri.queryParameters['oid'];
          req.response.statusCode = 200;
          if (oid == 'status') {
            req.response.write(jsonEncode({
              'Object': [
                {
                  'WANIP': '197.50.11.22',
                  'DeviceInfo': {
                    'ModelName': 'VMG3625-T50B',
                    'SerialNumber': 'ZYX123456',
                    'SoftwareVersion': 'V5.50(ABPM.6)',
                    'UpTime': 3600,
                  }
                }
              ]
            }));
          } else if (oid == 'lanhosts') {
            req.response.write(jsonEncode({
              'Object': [
                {
                  'lanhosts': [
                    {
                      'PhysAddress': 'AA:11:22:33:44:55',
                      'IPAddress': '192.168.1.15',
                      'HostName': 'Zyxel-Client',
                      'Active': true,
                      'InterfaceType': '802.11 5G',
                    }
                  ]
                }
              ]
            }));
          } else if (oid == 'REBOOT') {
            rebooted = true;
            req.response.write('{"result":"ZCFG_SUCCESS"}');
          }
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });
    });

    tearDown(() async => server.close(force: true));

    test('connects to Zyxel VMG3625-T50B, reads devices & reboots', () async {
      final client = AutoRouterClient(useNativeTransport: false);
      addTearDown(client.dispose);

      await client.login(RouterCredentials(
        host: baseUrl,
        username: 'admin',
        password: 'secret123',
        modelId: 'zyxel_vmg3625_t50b',
      ));

      final snap = await client.fetchAll();
      expect(snap.info.model, 'VMG3625-T50B');
      expect(snap.wan.ipv4Address, '197.50.11.22');
      expect(snap.devices.length, 1);
      expect(snap.devices.first.hostname, 'Zyxel-Client');
      expect(snap.devices.first.band, '5');

      await client.reboot();
      expect(rebooted, isTrue);
    });
  });
}
