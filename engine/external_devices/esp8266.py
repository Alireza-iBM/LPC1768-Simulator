from engine.external_devices.device_interface import ExternalDeviceInterface


class ESP8266(ExternalDeviceInterface):

    def __init__(self):
        self.connected = False
        self.wifi_enabled = False
        self.wifi_mode = 1
        self.ssid = None
        self.ip_address = None
        self.received_data = []
        self.sent_data = []

    def connect(self):
        self.connected = True
        return True

    def disconnect(self):
        self.connected = False
        self.wifi_enabled = False
        self.ssid = None
        self.ip_address = None

    def reset(self):
        self.wifi_enabled = False
        self.wifi_mode = 1
        self.ssid = None
        self.ip_address = None
        self.received_data.clear()
        self.sent_data.clear()

    def send(self, data):
        self.sent_data.append(data)

    def receive(self):
        if self.received_data:
            return self.received_data.pop(0)
        return None

    def process_at_command(self, command):
        command = command.strip().upper()

        if command == "AT":
            return "OK"

        if command == "AT+RST":
            self.reset()
            return "OK - ready"

        if command == "AT+CWMODE?":
            return f"+CWMODE:{self.wifi_mode}\r\nOK"
        
        if command.startswith("AT+CWMODE="):
            try:
                mode = int(command.split("=")[1])

                if mode not in (1, 2, 3):
                    return "ERROR"

                self.wifi_mode = mode
                return "OK"

            except ValueError:
                return "ERROR"
            
        if command == "AT+CWQAP":
            self.wifi_enabled = False
            self.ssid = None
            self.ip_address = None
            return "OK"
        
        return "ERROR"
    
    def get_state(self):
        return {
            "device": "ESP8266",
            "connected": self.connected,
            "wifi_enabled": self.wifi_enabled,
            "wifi_mode": self.wifi_mode,
            "ssid": self.ssid,
            "ip_address": self.ip_address
        }