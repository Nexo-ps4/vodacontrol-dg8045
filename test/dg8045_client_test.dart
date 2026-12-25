import 'dart:convert';
import 'dart:io';

import 'package:dg8045_controller/models/router_models.dart';
import 'package:dg8045_controller/services/dg8045_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Dg8045Client pure helpers', () {
    test('computeLoginHash matches Huawei Home Gateway SHA256+Base64 spec', () {
      final hash = Dg8045Client.computeLoginHash(
        username: 'vodafone',
        password: 'MySecretPassword',
        csrfParam: 'param123',
        csrfToken: 'token456',
      );
      expect(hash.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(hash), isTrue);
    });

    test('unwrapJson strips while(1); /* ... */ guard', () {
      const wrapped = 'while(1); /*{"errorCategory":"ok","csrf_param":"p2","csrf_token":"t2"}*/';
      final decoded = Dg8045Client.unwrapJson(wrapped) as Map<String, dynamic>;
      expect(decoded['errorCategory'], 'ok');
      expect(decoded['csrf_param'], 'p2');
      expect(decoded['csrf_token'], 't2');
    });

    test('extractCsrfFromHtml extracts meta tags regardless of attribute order', () {
      const html = '''
        <html><head>
        <meta name="csrf_param" content="abc_param">
        <meta content="xyz_token" name="csrf_token">
        </head></html>
      ''';
      final csrf = Dg8045Client.extractCsrfFromHtml(html);
      expect(csrf, isNotNull);
      expect(csrf!.param, 'abc_param');
      expect(csrf.token, 'xyz_token');
    });

    test('normalizeMac formats raw hex and colon-delimited MACs', () {
      expect(Dg8045Client.normalizeMac('a4-5e-60-c1-88-12'), 'A4:5E:60:C1:88:12');
      expect(Dg8045Client.normalizeMac('a45e60c18812'), 'A4:5E:60:C1:88:12');
    });
  });

  group('Dg8045Client end-to-end against mock DG8045 HTTP server', () {
    late HttpServer server;
    late String baseUrl;
    String currentParam = 'init_param';
    String currentToken = 'init_token';
    bool loggedIn = false;
    bool simulateStaleCsrfOnce = false;
    final List<Map<String, dynamic>> rules = [];
    String wifiSsid = 'Vodafone_Test';
    String wifiMode = 'b/g/n';
    String wifiRate = '0';
    bool wifiRadioOn = true;
    String dns1 = '';
    String dns2 = '';
    bool rebootCalled = false;
    bool pppResetCalled = false;

    setUp(() async {
      currentParam = 'init_param';
      currentToken = 'init_token';
      loggedIn = false;
      simulateStaleCsrfOnce = false;
      rules.clear();
      wifiSsid = 'Vodafone_Test';
      wifiMode = 'b/g/n';
      wifiRate = '0';
      wifiRadioOn = true;
      dns1 = '';
      dns2 = '';
      rebootCalled = false;
      pppResetCalled = false;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://${server.address.address}:${server.port}';

      server.listen((HttpRequest req) async {
        final path = req.uri.path;
        final res = req.response;

        void sendWrapped(Object data, {int status = 200}) {
          res.statusCode = status;
          res.headers.contentType = ContentType.json;
          res.write('while(1); /*${jsonEncode(data)}*/');
        }

        if (req.method == 'GET' && (path == '/' || path == '/html/advance.html')) {
          currentParam = 'p_${DateTime.now().microsecondsSinceEpoch}';
          currentToken = 't_${DateTime.now().microsecondsSinceEpoch}';
          res.headers.add('Set-Cookie', 'SessionID_R3=test_session_cookie; Path=/');
          res.headers.contentType = ContentType.html;
          res.write(
            '<html><head><meta name="csrf_param" content="$currentParam">'
            '<meta name="csrf_token" content="$currentToken"></head><body>DG8045</body></html>',
          );
          await res.close();
          return;
        }

        if (req.method == 'POST' && path == '/api/system/user_login') {
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          final data = body['data'] as Map<String, dynamic>;
          final expected = Dg8045Client.computeLoginHash(
            username: 'vodafone',
            password: 'secret123',
            csrfParam: currentParam,
            csrfToken: currentToken,
          );
          if (data['UserName'] == 'vodafone' && data['Password'] == expected) {
            loggedIn = true;
            currentParam = 'p_after_login';
            currentToken = 't_after_login';
            sendWrapped({
              'errorCategory': 'ok',
              'csrf_param': currentParam,
              'csrf_token': currentToken,
            });
          } else {
            sendWrapped({'errorCategory': 'user_pass_err'});
          }
          await res.close();
          return;
        }

        if (!loggedIn) {
          res.statusCode = 404;
          await res.close();
          return;
        }

        if (req.method == 'GET' && path == '/api/system/deviceinfo') {
          sendWrapped({
            'DeviceName': 'DG8045',
            'SerialNumber': 'SN99887766',
            'SoftwareVersion': 'V100R019C205B023',
            'HardwareVersion': 'VER.B',
            'UpTime': 7200,
          });
        } else if (req.method == 'GET' && path == '/api/ntwk/dslinfo') {
          sendWrapped({
            'Status': 'Up',
            'Modulation': 'VDSL2',
            'DownCurrRate': 30720,
            'UpCurrRate': 3072,
            'DownstreamMaxBitRate': 65536,
            'UpstreamMaxBitRate': 12288,
            'DownMargin': 13.5,
            'UpMargin': 16.0,
            'DownAttenuation': 12.2,
            'UpAttenuation': 8.1,
          });
        } else if (req.method == 'GET' && path == '/api/ntwk/wan') {
          sendWrapped([
            {
              'ID': 'WAN.1',
              'ConnectionStatus': 'Connected',
              'ServiceList': 'INTERNET',
              'IsDefault': true,
              'ConnectionType': 'IP_Routed_PPP',
              'IPv4Addr': '197.45.10.20',
              'IPv4Gateway': '197.45.10.1',
              'IPv4DnsServers': '62.240.110.197,62.240.110.198',
              'Username': 'user@vodafone.com.eg',
            }
          ]);
        } else if (req.method == 'GET' && path == '/api/system/HostInfo') {
          sendWrapped([
            {
              'MACAddress': 'AA:BB:CC:11:22:33',
              'IPAddress': '192.168.1.5',
              'HostName': 'Phone-1',
              'Active': true,
              'Layer2Interface': 'SSID1',
              'Rssi': -55,
            }
          ]);
        } else if (req.method == 'GET' && path == '/api/ntwk/macfilter') {
          sendWrapped(rules);
        } else if (req.method == 'GET' && path == '/api/ntwk/WlanBasic') {
          sendWrapped([
            {
              'ID': 'InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.',
              'FrequencyBand': '2.4GHz',
              'WifiSsid': wifiSsid,
              'WifiEnable': wifiRadioOn,
              'WifiSsidEnable': true,
              'WifiHideBroadcast': false,
              'WpaPreSharedKey': 'OldPass1234',
              'BeaconType': 'WPAand11i',
              'MixedEncryptionModes': 'TKIPandAESEncryption',
              'X_WlanIsolateControl': false,
              'Channel': 6,
              'X_Wlan11NBWControl': '20_40',
              'TransmitPower': 100,
              'WlanStandard': wifiMode,
              'MaxBitRate': wifiRate,
              'RegulatoryDomain': 'EG',
              'WMMEnable': true,
              'X_Wlan11NHtMcs': 33,
              'X_Wlan11NGIControl': 'Auto',
            }
          ]);
        } else if (req.method == 'GET' && path == '/api/ntwk/lan_server') {
          sendWrapped({
            'IPAddress': '192.168.1.1',
            'ServerEnable': true,
            'MinAddress': '192.168.1.2',
            'MaxAddress': '192.168.1.254',
            'DNSServerone': dns1,
            'DNSServertwo': dns2,
            'DnsRelayEnable': dns1.isEmpty,
          });
        } else if (req.method == 'POST') {
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          if (simulateStaleCsrfOnce) {
            simulateStaleCsrfOnce = false;
            sendWrapped({'errcode': 9007});
            await res.close();
            return;
          }
          if (path == '/api/ntwk/macfilter') {
            final action = body['action'];
            final data = body['data'] as Map<String, dynamic>;
            if (action == 'create') {
              rules.add({...data, 'ID': 'RULE_${rules.length + 1}'});
            } else if (action == 'delete') {
              rules.removeWhere((r) => r['ID'] == data['ID']);
            }
          } else if (path == '/api/ntwk/WlanBasic') {
            if (body['action'] == 'AllSsidSettings') {
              final list = body['data'] as List;
              wifiSsid = (list.first as Map)['ssid'].toString();
            } else if (body['action'] == 'SendSettings') {
              final cfg = (body['data'] as Map)['config2g'] as Map;
              wifiMode = cfg['mode'].toString();
              wifiRate = (cfg['rate'] ?? '0').toString();
            }
          } else if (path == '/api/ntwk/wlanradio') {
            wifiRadioOn = (body['data'] as Map)['Enable2G'] == true;
          } else if (path == '/api/ntwk/lan_server') {
            final d = body['data'] as Map;
            dns1 = (d['DNSServerone'] ?? '').toString();
            dns2 = (d['DNSServertwo'] ?? '').toString();
          } else if (path == '/api/ntwk/wan' && body['action'] == 'pppreset') {
            pppResetCalled = true;
          } else if (path == '/api/service/reboot.cgi') {
            rebootCalled = true;
          }
          sendWrapped({
            'errcode': 0,
            'csrf_param': currentParam,
            'csrf_token': currentToken,
          });
        } else {
          res.statusCode = 404;
        }
        await res.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('full workflow: login, fetch, block/unblock, Wi-Fi, speed limit, DNS, PPPoE, reboot', () async {
      final client = Dg8045Client();
      addTearDown(client.dispose);

      // 1. Login
      await client.login(RouterCredentials(
        host: baseUrl,
        username: 'vodafone',
        password: 'secret123',
      ));

      // 2. Fetch full snapshot
      final snap = await client.fetchAll();
      expect(snap.info.model, 'DG8045');
      expect(snap.dsl.isUp, isTrue);
      expect(snap.dsl.downCurrMbps, closeTo(30.0, 0.1));
      expect(snap.wan.ipv4Address, '197.45.10.20');
      expect(snap.devices.length, 1);
      expect(snap.devices.first.blocked, isFalse);
      expect(snap.wifiNetworks.first.ssid, 'Vodafone_Test');

      // 3. Block device with stale CSRF retry simulation (errcode 9007)
      simulateStaleCsrfOnce = true;
      await client.setDeviceBlocked('AA:BB:CC:11:22:33', true);
      final snapBlocked = await client.fetchAll();
      expect(snapBlocked.devices.first.blocked, isTrue);

      // 4. Unblock device
      await client.setDeviceBlocked('AA:BB:CC:11:22:33', false);
      final snapUnblocked = await client.fetchAll();
      expect(snapUnblocked.devices.first.blocked, isFalse);

      // 5. Update Wi-Fi SSID & apply 5.5 Mbps speed limit
      await client.updateWifiSsid(
        id: snap.wifiNetworks.first.id,
        ssid: 'Vodafone_Vivid',
        hidden: true,
        security: '11i',
        isolate: true,
        newPassword: 'NewStrongPassword!',
      );
      await client.updateWifiRadioAndSpeed(
        id: snap.wifiNetworks.first.id,
        speedRate: '5.5',
        channel: 11,
        width: '20',
        powerPct: 80,
      );
      final snapWifi = await client.fetchAll();
      expect(snapWifi.wifiNetworks.first.ssid, 'Vodafone_Vivid');
      expect(snapWifi.wifiNetworks.first.activeSpeedRate, '5.5');

      // 6. Toggle Wi-Fi radio & Update DNS & PPPoE Reconnect
      await client.setWifiRadioEnabled(false);
      await client.updateDns(
        primaryDns: '1.1.1.3',
        secondaryDns: '1.0.0.3',
        useIspDefault: false,
      );
      await client.reconnectPppoe();
      final snapNet = await client.fetchAll();
      expect(snapNet.wifiNetworks.first.radioEnabled, isFalse);
      expect(snapNet.dns.primaryDns, '1.1.1.3');
      expect(pppResetCalled, isTrue);

      // 7. Reboot
      await client.reboot();
      expect(rebootCalled, isTrue);
    });

    test('wrong password throws RouterErrorCode.badCredentials', () async {
      final client = Dg8045Client();
      addTearDown(client.dispose);
      await expectLater(
        () => client.login(RouterCredentials(
          host: baseUrl,
          username: 'vodafone',
          password: 'wrong-password',
        )),
        throwsA(isA<RouterException>()
            .having((e) => e.code, 'code', RouterErrorCode.badCredentials)),
      );
    });
  });

  group('Dg8045Client Huawei SCRAM-SHA-256 login (Vodafone DG8045 newer firmware)', () {
    late HttpServer server;
    late String baseUrl;
    const saltHex = '0123456789abcdef0123456789abcdef';
    const iterations = 100;
    const serverNonce = 'server_nonce_9876543210';
    String lastFirstNonce = '';
    bool loggedIn = false;

    setUp(() async {
      loggedIn = false;
      lastFirstNonce = '';
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://${server.address.address}:${server.port}';

      server.listen((HttpRequest req) async {
        final path = req.uri.path;
        final res = req.response;

        void sendJson(Object data, {int status = 200}) {
          res.statusCode = status;
          res.headers.contentType = ContentType.json;
          res.write('while(1); /*${jsonEncode(data)}*/');
        }

        if (req.method == 'GET' && (path == '/' || path == '/html/advance.html')) {
          res.headers.add('Set-Cookie', 'SessionID_R3=scram_sess; Path=/');
          res.headers.contentType = ContentType.html;
          res.write(
            '<html><head><meta name="csrf_param" content="sp1">'
            '<meta name="csrf_token" content="st1"></head></html>',
          );
          await res.close();
          return;
        }

        if (req.method == 'POST' && path == '/api/system/user_login_nonce') {
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          final data = body['data'] as Map<String, dynamic>;
          lastFirstNonce = data['firstnonce'].toString();
          sendJson({
            'err': 0,
            'salt': saltHex,
            'iterations': iterations,
            'servernonce': serverNonce,
            'csrf_param': 'sp2',
            'csrf_token': 'st2',
          });
          await res.close();
          return;
        }

        if (req.method == 'POST' && path == '/api/system/user_login_proof') {
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          final data = body['data'] as Map<String, dynamic>;
          final expectedProof = Dg8045Client.computeScramProof(
            password: 'vodafone1',
            saltHex: saltHex,
            iterations: iterations,
            firstNonce: lastFirstNonce,
            serverNonce: serverNonce,
          );
          if (data['clientproof'] == expectedProof && data['finalnonce'] == serverNonce) {
            loggedIn = true;
            sendJson({
              'err': 0,
              'serversignature': 'ok_sig',
              'csrf_param': 'sp3',
              'csrf_token': 'st3',
            });
          } else {
            sendJson({'err': 1, 'errorCategory': 'user_pass_err'});
          }
          await res.close();
          return;
        }

        if (!loggedIn) {
          res.statusCode = 401;
          await res.close();
          return;
        }

        if (req.method == 'GET' && path == '/api/system/deviceinfo') {
          sendJson({'DeviceName': 'DG8045', 'UpTime': 600});
        } else {
          sendJson([]);
        }
        await res.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('authenticates via SCRAM-SHA-256 user_login_nonce -> user_login_proof', () async {
      final client = Dg8045Client(preferNativeAndroid: false);
      addTearDown(client.dispose);

      await client.login(RouterCredentials(
        host: baseUrl,
        username: 'vodafone',
        password: 'vodafone1',
      ));

      final snap = await client.fetchAll();
      expect(snap.info.model, 'DG8045');
    });

    test('SCRAM rejects wrong password with badCredentials', () async {
      final client = Dg8045Client(preferNativeAndroid: false);
      addTearDown(client.dispose);

      await expectLater(
        () => client.login(RouterCredentials(
          host: baseUrl,
          username: 'vodafone',
          password: 'wrong',
        )),
        throwsA(isA<RouterException>()
            .having((e) => e.code, 'code', RouterErrorCode.badCredentials)),
      );
    });
  });
}
