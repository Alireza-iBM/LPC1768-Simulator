import math


class Instruments:
    def __init__(self, board, suffix=""):
        self.suffix = suffix
        self.board = board
        self.generator = dict(wave='Square', hz=5, duty=50, enabled=True)
        self.samples = []
        self.edges = {}

    def configure(self, opts):
        if not isinstance(opts, dict):
            raise ValueError('Expected generator settings.')
        wave, hz, duty, enabled = (opts.get(k) for k in ('wave','hz','duty','enabled'))
        if (wave not in ('Square','Sine','Triangle') or type(hz) is not int
                or not 1 <= hz <= 10000 or type(duty) is not int
                or not 1 <= duty <= 99 or type(enabled) is not bool):
            raise ValueError('Use 1–10000 Hz and 1–99% duty.')
        self.generator = dict(wave=wave,hz=hz,duty=duty,enabled=enabled)

    def now(self):
        m = self.board.machine
        if not m.realtime:
            return m.ticks*1000000000//max(1,m.core_clock_hz())
        return m.elapsed_ns

    def volts(self):
        g = self.generator
        if not g['enabled']:
            return None
        phase = self.now()*g['hz'] % 1000000000 / 1e9
        if g['wave']=='Sine':
            return 1.65*(1+math.sin(2*math.pi*phase))
        if g['wave']=='Triangle':
            return 3.3*(1-abs(2*phase-1))
        return 3.3 if phase<g['duty']/100 else 0.0

    def pwm(self):
        m = self.board.machine
        top = m.pwm_latched[0]
        if not top:
            return {}
        hz = m.peripheral_clock_hz(m.PWM) / (1 + m.regs.get(m.PWM + 12, 0)) / top
        result = {}
        for port, routes in enumerate(m.pwm_routes):
            for pin, channel in routes.items():
                pulse = m.pwm_pulse(channel)
                if pulse is None or m.regs.get(m.PIN + 0x68 + port * 4, 0) & (1 << pin):
                    continue
                onset, width = pulse
                duty = width / top
                pad = f'P{port}.{pin}'
                result[self.board.aliases.get(pad, pad)] = dict(hz=hz, duty=duty * 100, us=duty * 1e6 / hz)
        return result

    def capture(self, levels):
        if not self.board.parts.keys() & {'LA'+self.suffix,'SCOPE'+self.suffix}:
            return
        now = self.now()
        values = [levels.get('LA'+self.suffix+'.D'+str(i)) for i in range(8)]
        for channel in (1, 2):
            node = f'SCOPE{self.suffix}.CH{channel}'
            voltage = self.board.analog_voltage(node) if 'SCOPE'+self.suffix in self.board.parts else None
            values.append(levels.get(node) if voltage is None else round(voltage / 3.3, 5))
        if self.samples and self.board.machine.realtime:
            # Reconstruct periodic transitions since the last observation from
            # the previous timer phase, stopping at the current sample.
            prior = self.samples[-1][1:]
            events = {}
            for i,(start,period,width) in self.edges.items():
                if values[i] is None or prior[i] is None or not 0<width<period:
                    continue
                for origin, bit in ((start,1),(start+width,0)):
                    last = (now-origin)//period
                    first = max((self.last_ns-origin)//period+1,last-127)
                    for n in range(first,last+1):
                        events.setdefault(origin+n*period,{})[i]=bit
            for t,changes in sorted(events.items()):
                for idx,v in changes.items():
                    prior[idx]=v
                if prior!=self.samples[-1][1:]:
                    self.samples.append([t,*prior])
        self.last_ns = now
        self.edges = {}
        m = self.board.machine
        pwm = self.pwm()
        for group in self.board.nets:
            probes = [int(n[-1]) for n in group if n.startswith('LA'+self.suffix+'.D')]
            probes += [7+int(n[-1]) for n in group if n.startswith('SCOPE'+self.suffix+'.CH')]
            if not probes:
                continue
            source=self.board.generator(group)
            gen=source.generator if source else None
            for n in group:
                if n in pwm:
                    period = max(1,round(1e9/pwm[n]['hz']))
                    phase = max(0,m.regs.get(m.PWM+8,1)-1)/m.pwm_latched[0]
                    port, pin = self.board.pads[n]
                    channel = m.pwm_routes[port][pin]
                    onset, _ = m.pwm_pulse(channel)
                    params = (now + round(period * (onset / m.pwm_latched[0] - phase)),
                              period, round(1000 * pwm[n]['us']))
                elif gen and n.startswith('GEN') and gen['enabled'] and gen['wave']=='Square':
                    period=round(1e9/gen['hz'])
                    params=(0,period,round(period*gen['duty']/100))
                else:
                    continue
                for i in probes:
                    self.edges[i]=params
        if not self.samples or values!=self.samples[-1][1:]:
            self.samples.append([now,*values])
        del self.samples[:-256]

    def channels(self, start, stop, limit):
        rows = []
        for sample in self.samples:
            group = sample[start:stop]
            if not rows or rows[-1][1:]!=group:
                rows.append([sample[0],*group])
        return rows[-limit:]

    def read(self, levels):
        pwm = self.pwm()
        def source(pin):
            if levels.get(pin) is None:
                return None
            for net in self.board.nets:
                if pin in net:
                    for pad, info in pwm.items():
                        if pad in net:
                            return info
                    gen=self.board.generator(net)
                    g=gen.generator if gen else None
                    if g and g['enabled'] and g['wave']=='Square':
                        return dict(hz=g['hz'],duty=g['duty'],us=10000*g['duty']/g['hz'])
            return None
        pos,neg=(self.board.analog_voltage(n) for n in ('DMM'+self.suffix+'.V','DMM'+self.suffix+'.COM'))
        link=any({'DMM'+self.suffix+'.V','DMM'+self.suffix+'.COM'}<=net for net in self.board.nets)
        servo=source('SERVO'+self.suffix+'.SIG')
        angle=None
        if servo and 40<=servo['hz']<=60 and 500<=servo['us']<=2500:
            angle=max(0,min(180,round((servo['us']-1000)*.18,1)))
        return dict(pwm=pwm,servo=angle,pulse=servo,logic=self.channels(1,9,256) if "LA"+self.suffix in self.board.parts else [],
                    generator=self.generator.copy(),genV=self.volts() if 'GEN'+self.suffix in self.board.parts else None,
                    voltage=None if pos is None or neg is None else pos-neg,
                    linked=link,frequency=source('DMM'+self.suffix+'.V'))