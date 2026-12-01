import unittest

from engine.external_devices.esp8266 import ESP8266


class TestESP8266(unittest.TestCase):

    def setUp(self):
        self.device = ESP8266()

    def test_initial_state(self):
        self.assertFalse(self.device.connected)
        self.assertFalse(self.device.wifi_enabled)
        self.assertEqual(self.device.wifi_mode, 1)

    def test_connect(self):
        self.assertTrue(self.device.connect())
        self.assertTrue(self.device.connected)

    def test_disconnect(self):
        self.device.connect()
        self.device.disconnect()

        self.assertFalse(self.device.connected)
        self.assertFalse(self.device.wifi_enabled)

    def test_at_command(self):
        self.assertEqual(
            self.device.process_at_command("AT"),
            "OK"
        )

    def test_wifi_mode(self):
        result = self.device.process_at_command("AT+CWMODE=2")

        self.assertEqual(result, "OK")
        self.assertEqual(self.device.wifi_mode, 2)

    def test_invalid_wifi_mode(self):
        result = self.device.process_at_command("AT+CWMODE=5")

        self.assertEqual(result, "ERROR")

    def test_send_receive(self):
        self.device.send("Hello ESP8266")

        self.assertEqual(self.device.sent_data, ["Hello ESP8266"])

        self.device.received_data.append("Hello MCU")

        self.assertEqual(self.device.receive(), "Hello MCU")
        self.assertIsNone(self.device.receive())

    def test_reset(self):
        self.device.send("Test")
        self.device.received_data.append("Data")
        self.device.wifi_mode = 3

        self.device.reset()

        self.assertEqual(self.device.wifi_mode, 1)
        self.assertEqual(self.device.sent_data, [])
        self.assertEqual(self.device.received_data, [])

    def test_get_state(self):
        state = self.device.get_state()

        self.assertEqual(state["device"], "ESP8266")
        self.assertFalse(state["connected"])
        self.assertEqual(state["wifi_mode"], 1)

    def test_wifi_mode_query(self):
        self.device.wifi_mode = 3

        result = self.device.process_at_command("AT+CWMODE?")

        self.assertEqual(result, "+CWMODE:3\r\nOK")

    def test_wifi_disconnect_command(self):
        self.device.wifi_enabled = True
        self.device.ssid = "TestNetwork"
        self.device.ip_address = "192.168.1.10"

        result = self.device.process_at_command("AT+CWQAP")

        self.assertEqual(result, "OK")
        self.assertFalse(self.device.wifi_enabled)
        self.assertIsNone(self.device.ssid)
        self.assertIsNone(self.device.ip_address)

    def test_invalid_wifi_mode_text(self):
        result = self.device.process_at_command("AT+CWMODE=abc")

        self.assertEqual(result, "ERROR")
        self.assertEqual(self.device.wifi_mode, 1)

if __name__ == "__main__":
    unittest.main()