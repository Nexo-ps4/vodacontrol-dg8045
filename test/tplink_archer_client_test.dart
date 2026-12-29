import 'dart:convert';
import 'dart:io';

import 'package:dg8045_controller/models/router_catalog.dart';
import 'package:dg8045_controller/models/router_models.dart';
import 'package:dg8045_controller/services/auto_router_client.dart';
import 'package:dg8045_controller/services/tplink_archer_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// Deterministic small-ish 512-bit RSA modulus (128 hex chars, e = 0x10001) for
/// pure-Dart PKCS#1 v1.5 unit tests against a mock TP-Link Archer AX72 server.
const _testModulus512 =
    'c5f6a1b9384e7d21f09b4a6c8e1234567890abcdef1234567890abcdef123456'
    '9876543210fedcba9876543210fedcba9876543210fedcba9876543210fedcb7';

void main() {
  group('TpLinkArcherClient (TP-Link Archer AX72)', () {
    test('end-to-end login, fetchAll, Wi-Fi 2.4G/5G, block/unblock, DNS, reboot & AutoRouterClient detection', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = 'http://127.0.0.1:${server.port}';

      var wifi2gSsid = 'Archer_AX72_2G';
      var wifi2gOn = 'on';
      var wifi5gOn = 'on';
      var wifi5gChannel = '36';
      var priDns = '0.0.0.0';
      var sndDns = '0.0.0.0';
      var aclEnabled = 'off';
      var aclMode = 'black';
      final blacklist = <Map<String, String>>[];
      var rebooted = false;
      var loggedOut = false;

      server.listen((req) async {
        final path = req.uri.path;
        final formParam = req.uri.queryParameters['form'] ?? '';
        final rawBody = await utf8.decoder.bind(req).join();
        final fields = rawBody.isNotEmpty
            ? Uri.splitQueryString(rawBody)
            : <String, String>{};

        void sendJson(Map<String, dynamic> obj, {int status = 200}) {
          req.response
            ..statusCode = status
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(obj));
          req.response.close();
        }

        // Plain-JSON helper for non-Android unit test AES pass-through
        Map<String, String> decodeDataFields() {
          final enc = fields['data'];
          if (enc != null && enc.isNotEmpty) {
            final plain = utf8.decode(base64Decode(enc));
            return Uri.splitQueryString(plain);
          }
          return fields;
        }

        void sendEncrypted(Map<String, dynamic> inner) {
          final encoded = base64Encode(utf8.encode(jsonEncode(inner)));
          sendJson({'data': encoded});
        }

        if (path == '/cgi-bin/luci/;stok=/login') {
          if (formParam == 'keys') {
            sendJson({
              'success': true,
              'data': {
                'password': [_testModulus512, '10001'],
              },
            });
            return;
          }
          if (formParam == 'auth') {
            sendJson({
              'success': true,
              'data': {
                'key': [_testModulus512, '10001'],
                'seq': 123456,
              },
            });
            return;
          }
          if (formParam == 'login') {
            final dec = decodeDataFields();
            final encPwd = dec['password'] ?? '';
            if (encPwd.length == _testModulus512.length) {
              req.response.headers
                  .add('Set-Cookie', 'sysauth=ax72_cookie_val; path=/');
              sendEncrypted({
                'success': true,
                'data': {'stok': 'ax72_live_stok_token'},
              });
            } else {
              sendEncrypted({
                'success': false,
                'errorcode': 'login_failed',
                'data': {'attemptsAllowed': 4},
              });
            }
            return;
          }
        }

        if (!path.startsWith('/cgi-bin/luci/;stok=ax72_live_stok_token/')) {
          sendJson({'success': false, 'errorcode': 'timeout'});
          return;
        }

        final sub = path.replaceFirst(
          '/cgi-bin/luci/;stok=ax72_live_stok_token/',
          '',
        );
        final dec = decodeDataFields();
        final op = dec['operation'] ?? 'read';

        if (sub == 'admin/firmware' && formParam == 'upgrade') {
          sendEncrypted({
            'success': true,
            'data': {
              'model': 'Archer AX72',
              'firmware_version': '1.4.5 Build 20260401',
              'hardware_version': 'Archer AX72 v1.0',
            },
          });
          return;
        }

        if (sub == 'admin/status' && formParam == 'all') {
          sendEncrypted({
            'success': true,
            'data': {
              'wan_ipv4_ipaddr': '41.44.12.90',
              'wan_ipv4_gateway': '41.44.12.1',
              'wan_ipv4_uptime': 86400,
              'wan_ipv4_pridns': '1.1.1.1',
              'wan_ipv4_snddns': '8.8.8.8',
              'conn_type': 'pppoe',
              'lan_ipv4_ipaddr': '192.168.0.1',
              'lan_macaddr': 'AA-BB-CC-11-22-33',
              'wireless_2g_enable': wifi2gOn,
              'wireless_5g_enable': wifi5gOn,
              'access_devices_wired': [
                {
                  'macaddr': '11-22-33-44-55-66',
                  'ipaddr': '192.168.0.10',
                  'hostname': 'Gaming-PC',
                  'wire_type': 'wired',
                },
              ],
              'access_devices_wireless_host': [
                {
                  'macaddr': 'AA-11-22-33-44-55',
                  'ipaddr': '192.168.0.20',
                  'hostname': 'Sherif-Phone',
                  'wire_type': '5G',
                },
              ],
            },
          });
          return;
        }

        if (sub == 'admin/status' && formParam == 'perf') {
          sendEncrypted({
            'success': true,
            'data': {'mem_usage': 0.42, 'cpu_usage': 0.15},
          });
          return;
        }

        if (sub == 'admin/smart_network' && formParam == 'game_accelerator') {
          sendEncrypted({
            'success': true,
            'data': [
              {
                'mac': 'AA-11-22-33-44-55',
                'ip': '192.168.0.20',
                'deviceName': 'Sherif-Phone',
                'deviceTag': '5G',
                'onlineTime': 3600,
                'downloadSpeed': 204800,
                'uploadSpeed': 51200,
                'signal': -52,
                'txrate': 866,
              },
            ],
          });
          return;
        }

        if (sub == 'admin/wireless' && formParam == 'wireless_2g') {
          if (op == 'write') {
            wifi2gOn = dec['wireless_2g_enable'] ?? dec['enable'] ?? wifi2gOn;
            wifi2gSsid = dec['wireless_2g_ssid'] ?? wifi2gSsid;
            sendEncrypted({'success': true, 'data': {}});
            return;
          }
          sendEncrypted({
            'success': true,
            'data': {
              'wireless_2g_enable': wifi2gOn,
              'wireless_2g_ssid': wifi2gSsid,
              'wireless_2g_psk_key': 'ax72pass24',
              'wireless_2g_hidden': 'off',
              'wireless_2g_encryption': 'psk',
              'wireless_2g_channel': '6',
              'wireless_2g_htmode': '40',
              'wireless_2g_txpower': 'high',
            },
          });
          return;
        }

        if (sub == 'admin/wireless' && formParam == 'wireless_5g') {
          if (op == 'write') {
            wifi5gOn = dec['wireless_5g_enable'] ?? dec['enable'] ?? wifi5gOn;
            wifi5gChannel = dec['wireless_5g_channel'] ?? wifi5gChannel;
            sendEncrypted({'success': true, 'data': {}});
            return;
          }
          sendEncrypted({
            'success': true,
            'data': {
              'wireless_5g_enable': wifi5gOn,
              'wireless_5g_ssid': 'Archer_AX72_5G',
              'wireless_5g_psk_key': 'ax72pass5g',
              'wireless_5g_hidden': 'off',
              'wireless_5g_encryption': 'psk',
              'wireless_5g_channel': wifi5gChannel,
              'wireless_5g_htmode': '160',
              'wireless_5g_txpower': 'high',
            },
          });
          return;
        }

        if (sub == 'admin/dhcps' && formParam == 'setting') {
          if (op == 'write') {
            priDns = dec['pri_dns'] ?? priDns;
            sndDns = dec['snd_dns'] ?? sndDns;
            sendEncrypted({'success': true, 'data': {}});
            return;
          }
          sendEncrypted({
            'success': true,
            'data': {
              'enable': 'on',
              'ipaddr_start': '192.168.0.100',
              'ipaddr_end': '192.168.0.249',
              'leasetime': '120',
              'pri_dns': priDns,
              'snd_dns': sndDns,
            },
          });
          return;
        }

        if (sub == 'admin/access_control') {
          if (formParam == 'enable') {
            if (op == 'write') aclEnabled = dec['enable'] ?? aclEnabled;
            sendEncrypted({'success': true, 'data': {'enable': aclEnabled}});
            return;
          }
          if (formParam == 'mode') {
            if (op == 'write') aclMode = dec['access_mode'] ?? aclMode;
            sendEncrypted({'success': true, 'data': {'access_mode': aclMode}});
            return;
          }
          if (formParam == 'black_list') {
            if (op == 'insert') {
              final item = jsonDecode(dec['new'] ?? '{}') as Map<String, dynamic>;
              blacklist.add({
                'name': (item['name'] ?? '').toString(),
                'mac': (item['mac'] ?? '').toString(),
                'key': 'key-${blacklist.length}',
              });
              sendEncrypted({'success': true, 'data': blacklist});
              return;
            }
            if (op == 'remove') {
              final idx = int.tryParse(dec['index'] ?? '-1') ?? -1;
              if (idx >= 0 && idx < blacklist.length) blacklist.removeAt(idx);
              sendEncrypted({'success': true, 'data': blacklist});
              return;
            }
            sendEncrypted({'success': true, 'data': blacklist});
            return;
          }
        }

        if (sub == 'admin/system' && formParam == 'reboot') {
          rebooted = true;
          sendEncrypted({'success': true, 'data': {}});
          return;
        }
        if (sub == 'admin/system' && formParam == 'logout') {
          loggedOut = true;
          sendEncrypted({'success': true, 'data': {}});
          return;
        }

        sendEncrypted({'success': true, 'data': {}});
      });

      // 1. Auto-detect via AutoRouterClient (Auto mode!)
      final autoClient = AutoRouterClient(useNativeTransport: false);
      addTearDown(autoClient.dispose);
      await autoClient.login(RouterCredentials(
        host: url,
        username: 'admin',
        password: 'myAx72Password',
        modelId: RouterCatalog.autoId,
      ));

      final snap = await autoClient.fetchAll();
      expect(snap.info.model, 'TP-Link Archer AX72');
      expect(snap.info.softwareVersion, '1.4.5 Build 20260401');
      expect(snap.info.memoryPercent, 42);
      expect(snap.wan.connected, isTrue);
      expect(snap.wan.ipv4Address, '41.44.12.90');
      expect(snap.has5Ghz, isTrue);
      expect(snap.wifiNetworks.length, 2);
      expect(snap.wifiNetworks[0].ssid, 'Archer_AX72_2G');
      expect(snap.wifiNetworks[1].ssid, 'Archer_AX72_5G');
      expect(snap.devices.length, 2);
      final phone = snap.devices.firstWhere((d) => d.hostname == 'Sherif-Phone');
      expect(phone.band, '5');
      expect(phone.rssiDbm, -52);
      expect(phone.liveKbps, closeTo(250.0, 0.5));

      // 2. Update Wi-Fi SSID & Channel
      await autoClient.updateWifiSsid(
        id: 'wireless_2g',
        ssid: 'Home_WiFi6_2G',
        hidden: false,
        security: 'WPAand11i',
        isolate: false,
        newPassword: 'newStrongPassword',
      );
      await autoClient.updateWifiRadioAndSpeed(
        id: 'wireless_5g',
        speedRate: 'default',
        channel: 44,
        width: '160MHz',
        powerPct: 100,
      );
      expect(wifi2gSsid, 'Home_WiFi6_2G');
      expect(wifi5gChannel, '44');

      // 3. Block & Unblock Device via Access Control Blacklist
      await autoClient.setDeviceBlocked('AA:11:22:33:44:55', true);
      expect(aclEnabled, 'on');
      expect(blacklist.length, 1);
      expect(blacklist.first['mac'], 'AA-11-22-33-44-55');

      final snapBlocked = await autoClient.fetchAll();
      expect(
        snapBlocked.devices.firstWhere((d) => d.mac == 'AA:11:22:33:44:55').blocked,
        isTrue,
      );

      await autoClient.setDeviceBlocked('AA:11:22:33:44:55', false);
      expect(blacklist, isEmpty);

      // 4. DNS Update
      await autoClient.updateDns(
        primaryDns: '1.1.1.3',
        secondaryDns: '1.0.0.3',
        useIspDefault: false,
      );
      expect(priDns, '1.1.1.3');
      expect(sndDns, '1.0.0.3');

      // 5. Logout & Reboot
      await autoClient.logout();
      expect(loggedOut, isTrue);

      await autoClient.login(RouterCredentials(
        host: url,
        username: 'admin',
        password: 'myAx72Password',
        modelId: 'tplink_archer_ax72',
      ));
      await autoClient.reboot();
      expect(rebooted, isTrue);
    });

    test('rejects wrong password with RouterErrorCode.badCredentials', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final url = 'http://127.0.0.1:${server.port}';

      server.listen((req) async {
        final formParam = req.uri.queryParameters['form'] ?? '';
        await utf8.decoder.bind(req).join();
        void sendJson(Map<String, dynamic> obj) {
          req.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(obj));
          req.response.close();
        }

        if (formParam == 'keys') {
          sendJson({
            'success': true,
            'data': {
              'password': [_testModulus512, '10001'],
            },
          });
          return;
        }
        if (formParam == 'auth') {
          sendJson({
            'success': true,
            'data': {
              'key': [_testModulus512, '10001'],
              'seq': 999,
            },
          });
          return;
        }
        final inner = jsonEncode({
          'success': false,
          'errorcode': 'login_failed',
          'data': {'attemptsAllowed': 3},
        });
        sendJson({'data': base64Encode(utf8.encode(inner))});
      });

      final client = TpLinkArcherClient(
        spec: RouterCatalog.byId('tplink_archer_ax72')!,
        useNativeTransport: false,
      );
      addTearDown(client.dispose);

      await expectLater(
        () => client.login(RouterCredentials(
          host: url,
          username: 'admin',
          password: 'wrong-password',
        )),
        throwsA(
          isA<RouterException>()
              .having((e) => e.code, 'code', RouterErrorCode.badCredentials),
        ),
      );
    });
  });
}
