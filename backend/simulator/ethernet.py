"""LPC1768 EMAC descriptor rings and an isolated Ethernet link (UM10360 ch. 10)."""
from collections import deque
from struct import pack, unpack
from zlib import crc32

BASE = 0x50000000
MAC1, MAC2, MAXF, MCMD, MADR, MWTD, MRDD, MIND = 0, 4, 0x14, *range(0x24, 0x38, 4)
COMMAND, STATUS, RX_DESC, RX_STATUS, RX_COUNT, RX_PRODUCE, RX_CONSUME = range(0x100, 0x11C, 4)
TX_DESC, TX_STATUS, TX_COUNT, TX_PRODUCE, TX_CONSUME = range(0x11C, 0x130, 4)
FILTER = 0x200
INT_STATUS, INT_ENABLE, INT_CLEAR, INT_SET = range(0xFE0, 0xFF0, 4)
RX_ERROR, RX_FINISHED, RX_DONE = 2, 4, 8
TX_ERROR, TX_FINISHED, TX_DONE = 32, 64, 128
LAST, INTERRUPT = 1 << 30, 1 << 31
BROADCAST = b'\xff' * 6
MAX_FRAME = 2048

MAC_REGISTERS = {*range(0, 0x38, 4), 0x40, 0x44, 0x48}
OFFSETS = MAC_REGISTERS | {*range(COMMAND, TX_CONSUME + 1, 4), 0x158, 0x15C,
    0x160, 0x170, 0x174, FILTER, 0x204, 0x208, 0x210, 0x214,
    INT_STATUS, INT_ENABLE, INT_CLEAR, INT_SET, 0xFF4, 0xFFC}
READ_ONLY = {MRDD, MIND, STATUS, RX_PRODUCE, TX_CONSUME, INT_STATUS,
             0x158, 0x15C, 0x160, 0x174, 0x204, 0xFFC}
MASKS = {RX_DESC: ~3, RX_STATUS: ~7, TX_DESC: ~3, TX_STATUS: ~3,
         RX_COUNT: 0xFFFF, TX_COUNT: 0xFFFF, RX_CONSUME: 0xFFFF, TX_PRODUCE: 0xFFFF,
         INT_ENABLE: 0x30FF, 0xFF4: 1 << 31, 0x40: 0xFFFF, 0x44: 0xFFFF, 0x48: 0xFFFF}


class Ethernet:
    def __init__(self, machine):
        self.machine = machine
        self.regs = dict.fromkeys(OFFSETS, 0)
        self.regs.update({MAC1: 0x8000, 0x10: 0x370F, MAXF: 1536})
        # The virtual RMII link uses a DP83848-compatible PHY at address 1.
        self.phy = {0: 0x3100, 1: 0x786D, 2: 0x2000, 3: 0x5C90,
                    4: 0x01E1, 5: 0x41E1, 6: 1, 0x10: 0x15}
        self.frames = deque(maxlen=64)
        self.sent = self.received = 0
        self.tx_fragment = bytearray()
        self.tx_invalid = False
        self.peer = EthernetPeer(self)

    @property
    def powered(self):
        return bool(self.machine.regs[self.machine.SC + 0xC4] & (1 << 30))

    @property
    def link(self):
        return self.powered and not self.phy[0] & ((1 << 11) | (1 << 10))

    @property
    def rx_enabled(self):
        return (self.link and not self.regs[0xFF4] and self.regs[COMMAND] & 1
                and self.regs[MAC1] & 0x8C01 == 1)

    def request_irq(self):
        if (self.powered and self.machine.active_irq != 28
                and self.regs[INT_STATUS] & self.regs[INT_ENABLE]):
            self.machine.pending_irq |= 1 << 28

    def read(self, offset):
        r = self.regs
        if not self.powered or r[0xFF4] and offset != 0xFF4:
            return 0
        if offset == STATUS:
            return int(bool(self.rx_enabled and self._free_rx()))
        if offset == MIND:
            return r[MCMD] & 2
        return r.get(offset, 0)

    def _phy_access(self, offset, value):
        r = self.regs
        address, register = (r[MADR] >> 8) & 31, r[MADR] & 31
        if offset == MWTD:
            if address == 1 and register not in (1, 2, 3, 5, 6, 0x10):
                self.phy[register] = (0x3100 if value & 0x8000 else value & 0x7DFF) if register == 0 else value & 0xFFFF
        elif r[MCMD] & 3:
            data = self.phy.get(register, 0) if address == 1 else 0xFFFF
            if register in (1, 0x10) and address == 1 and not self.link:
                data &= ~(0x24 if register == 1 else 0x11)
            r[MRDD] = data

    def write(self, offset, value, mask):
        r = self.regs
        if (not self.powered or r[0xFF4] and offset != 0xFF4
                or offset not in OFFSETS or offset in READ_ONLY):
            return
        if offset == INT_CLEAR:
            r[INT_STATUS] &= ~(value & mask)
        elif offset == INT_SET:
            r[INT_STATUS] |= value & mask & 0x30FF
        elif offset == COMMAND:
            command = (r[COMMAND] & ~mask) | (value & mask)
            if command & 8:
                for register in OFFSETS - MAC_REGISTERS:
                    r[register] = 0
            if command & 0x18:
                r[TX_PRODUCE] = r[TX_CONSUME] = 0
                self.tx_fragment.clear()
                self.tx_invalid = False
                r[INT_STATUS] &= ~0xF0
            if command & 0x28:
                r[RX_PRODUCE] = r[RX_CONSUME] = 0
                r[INT_STATUS] &= ~0x0F
            r[COMMAND] = command & 0x7C3
        else:
            r[offset] = ((r[offset] & ~mask) | (value & mask)) & MASKS.get(offset, 0xFFFFFFFF)
            if offset in (MCMD, MADR, MWTD):
                self._phy_access(offset, r[offset])
        if offset in (COMMAND, MAC1, TX_PRODUCE, 0xFF4):
            self._transmit()
        self.request_irq()

    @staticmethod
    def _sram(address, size):
        return (0x10000000 <= address < address + size <= 0x10008000
                or 0x2007C000 <= address < address + size <= 0x20084000)

    def _descriptor(self, base, index):
        address = self.regs[base] + 8 * index
        if self._sram(address, 8):
            return unpack('<II', self.machine.uc.mem_read(address, 8))
        return 0, 0

    def _transmit(self):
        r = self.regs
        if not self.link or r[0xFF4] or not r[COMMAND] & 2 or r[MAC1] & 0x8300:
            return
        count, end, index = r[TX_COUNT] + 1, r[TX_PRODUCE], r[TX_CONSUME]
        if end >= count or index >= count:
            r[INT_STATUS] |= TX_ERROR
            return
        uc = self.machine.uc
        while index != end:
            address, control = self._descriptor(TX_DESC, index)
            size = (control & 0x7FF) + 1
            status = r[TX_STATUS] + 4 * index
            valid = (self._sram(address, size) and self._sram(status, 4)
                     and len(self.tx_fragment) + size <= MAX_FRAME + 4)
            self.tx_invalid |= not valid
            if valid and not self.tx_invalid:
                self.tx_fragment.extend(uc.mem_read(address, size))
            if self._sram(status, 4):
                uc.mem_write(status, pack('<I', 0xA0000000 if self.tx_invalid else 0))
            index = r[TX_CONSUME] = (index + 1) % count
            if control & LAST:
                if not self.tx_invalid:
                    self._send_frame(bytes(self.tx_fragment), control)
                self.tx_fragment.clear()
                self.tx_invalid = False
            if not valid:
                r[INT_STATUS] |= TX_ERROR
            if control & INTERRUPT:
                r[INT_STATUS] |= TX_DONE
            if index == end:
                r[INT_STATUS] |= TX_FINISHED

    def _send_frame(self, frame, control):
        if control & (1 << 26):
            pad, add_crc = (control >> 28) & 1, (control >> 29) & 1
        else:
            pad, add_crc = self.regs[MAC2] & 0x20, self.regs[MAC2] & 0x30
        # The peer sees frames without FCS. A driver disabling hardware CRC
        # sends its own trailing FCS if present.
        if not add_crc and len(frame) >= 18 and frame[-4:] == pack('<I', crc32(frame[:-4])):
            frame = frame[:-4]
        if pad:
            frame = frame.ljust(60, b'\0')
        if not 14 <= len(frame) <= MAX_FRAME:
            self.regs[INT_STATUS] |= TX_ERROR
            return
        self.frames.append(frame)
        self.sent += 1
        self.regs[0x15C] = len(frame) + 4
        if self.regs[MAC1] & 0x10 or self.phy[0] & (1 << 14):
            self.receive(frame)
        else:
            self.peer.on_frame(frame)

    def _free_rx(self):
        r = self.regs
        return (r[RX_CONSUME] - r[RX_PRODUCE] - 1) % (r[RX_COUNT] + 1)

    def _accept(self, destination):
        r = self.regs
        flags = r[FILTER]
        station = b''.join(r[offset].to_bytes(2, 'big') for offset in (0x40, 0x44, 0x48))
        if flags & 32 and destination == station:
            return True
        if destination == BROADCAST:
            return bool(flags & 2)
        multicast = destination[0] & 1
        return bool(flags & (4 if multicast else 1))

    def receive(self, frame):
        """Inject a frame without preamble or FCS on the virtual link."""
        r = self.regs
        if not 14 <= len(frame) <= MAX_FRAME:
            raise ValueError('Ethernet frame must contain 14 to 2048 bytes.')
        if not self.rx_enabled or not (r[COMMAND] & 0x80 or self._accept(frame[:6])):
            return False
        frame = frame.ljust(60, b'\0')
        frame += pack('<I', crc32(frame))
        if len(frame) > (r[MAXF] & 0xFFFF):
            r[INT_STATUS] |= RX_ERROR
            self.request_irq()
            return False
        count, index = r[RX_COUNT] + 1, r[RX_PRODUCE]
        remaining = frame
        fragments = []
        destination = frame[:6]
        flags = (1 << 22 if destination == BROADCAST else 1 << 21 if destination[0] & 1 else 0)
        for _ in range(self._free_rx()):
            address, control = self._descriptor(RX_DESC, index)
            fragment = remaining[:(control & 0x7FF) + 1]
            status = r[RX_STATUS] + 8 * index
            if not self._sram(address, len(fragment)) or not self._sram(status, 8):
                break
            remaining = remaining[len(fragment):]
            info = len(fragment) - 1 | flags | (0 if remaining else LAST)
            fragments.append((address, fragment, status, info, control))
            index = (index + 1) % count
            if not remaining:
                break
        if remaining:
            r[INT_STATUS] |= RX_ERROR
            self.request_irq()
            return False
        for address, fragment, status, info, control in fragments:
            self.machine.uc.mem_write(address, fragment)
            self.machine.uc.mem_write(status, pack('<II', info, 0))
            if control & INTERRUPT:
                r[INT_STATUS] |= RX_DONE
        r[RX_PRODUCE] = index
        if not self._free_rx():
            r[INT_STATUS] |= RX_FINISHED
        self.received += 1
        r[0x160] = len(frame) | 1 << 23
        self.request_irq()
        return True

    def snapshot(self):
        return {'link': self.link, 'receiveEnabled': bool(self.rx_enabled),
                'received': self.received, 'sent': self.sent, 'ping': self.peer.status()}


def checksum(data):
    data = bytes(data)
    if len(data) % 2:
        data += b'\0'
    total = sum(unpack(f'!{len(data) // 2}H', data))
    while total >> 16:
        total = (total & 0xFFFF) + (total >> 16)
    return total ^ 0xFFFF


class EthernetPeer:
    """One local ARP/ICMP peer. The emulated firmware constructs the reply."""
    MAC = b'\x02\x00\x00\x00\x00\xfe'
    PAYLOAD = b'LPC1768 virtual link'

    def __init__(self, ethernet):
        self.ethernet = ethernet
        self.sequence = 0
        self.target = self.source = None
        self.result = None
        self.deadline = 0

    def status(self):
        if self.result in ('arp', 'echo') and self.ethernet.machine.elapsed_ns >= self.deadline:
            self.result = 'timeout'
        return self.result

    def ping(self, source, target):
        self.sequence = (self.sequence + 1) & 0xFFFF
        self.source, self.target = source, target
        self.result = 'arp'
        self.deadline = self.ethernet.machine.elapsed_ns + 3_000_000_000
        request = BROADCAST + self.MAC + bytes.fromhex('0806 0001 0800 0604 0001')
        if not self.ethernet.receive(request + self.MAC + source + bytes(6) + target):
            self.result = None
            raise ValueError('Firmware Ethernet RX is disabled, full or filtering broadcast frames.')

    def on_frame(self, frame):
        self.status()
        if self.result == 'arp' and len(frame) >= 42 and (
            frame[:6] == self.MAC and frame[12:22] == bytes.fromhex('0806 0001 0800 0604 0002')
            and frame[22:28] == frame[6:12] and frame[28:42] == self.target + self.MAC + self.source
        ):
            self._echo_request(frame[6:12])
        elif self.result == 'echo' and frame[:6] == self.MAC and frame[12:14] == b'\x08\x00':
            self._verify_reply(frame[14:])

    def _echo_request(self, destination):
        echo = bytearray(pack('!BBHHH', 8, 0, 0, 0x1768, self.sequence) + self.PAYLOAD)
        echo[2:4] = pack('!H', checksum(echo))
        ip = bytearray(pack('!BBHHHBBH4s4s', 0x45, 0, 20 + len(echo), self.sequence,
                            0, 64, 1, 0, self.source, self.target))
        ip[10:12] = pack('!H', checksum(ip))
        frame = destination + self.MAC + b'\x08\x00' + ip + echo
        self.result = 'echo' if self.ethernet.receive(frame) else 'rxFull'

    def _verify_reply(self, ip):
        if len(ip) < 28 or ip[0] >> 4 != 4 or ip[9] != 1:
            return
        header = (ip[0] & 15) * 4
        length = int.from_bytes(ip[2:4], 'big')
        if not 20 <= header <= length - 8 <= len(ip) - 8:
            return
        echo = ip[header:length]
        if (ip[12:20] == self.target + self.source and not checksum(ip[:header])
                and not checksum(echo) and echo[:2] == b'\0\0'
                and echo[4:] == pack('!HH', 0x1768, self.sequence) + self.PAYLOAD):
            self.result = 'reply'
