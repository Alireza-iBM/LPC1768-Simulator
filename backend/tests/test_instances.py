import pytest
from simulator.runtime import Runtime
from simulator.mbed_board import MODULES

@pytest.fixture
def rt():
    r=Runtime(start_worker=False, board_model='om11043')
    yield r
    r.close()

@pytest.mark.parametrize('kind',list(MODULES))
def test_two_devices(rt,kind):
    b=rt.machine.board
    pin=MODULES[kind].split()[0]
    for index,name in enumerate((kind,kind+'#2')):
        b.patch(dict(op='place',part=name,position=[130*index,480]))
        b.patch(dict(op='add',a='P1.'+str(index),b=name+'.'+pin))
    assert len(b.lab()['parts'])==2
    b.patch(dict(op='detach',part=kind))
    assert b.lab()['wires']==[['P1.1',kind+'#2.'+pin]]
    rt.control('reset')
    assert kind+'#2' in rt.snapshot()['lab']['parts']

def test_eight_independent_leds(rt):
    b=rt.machine.board
    pins=[]
    for i in range(8):
        name='LED' if i==0 else f'LED#{i+1}'
        pins.append(name+'.IN')
        b.patch(dict(op='place',part=name,position=[-255+170*(i%4),483+150*(i//4)]))
        b.patch(dict(op='add',a=f'P2.{i}',b=pins[-1]))
    for pattern in range(256):
        rt.machine.gpio[2].direction=255
        rt.machine.gpio[2].latch=pattern
        levels=b.lab()['levels']
        assert sum(levels[k]<<i for i,k in enumerate(pins))==pattern

def test_controls(rt):
    b=rt.machine.board
    for i,kind in enumerate(['POT','KEY','GEN','DMM','LCD','LA','SCOPE']):
        for suffix in ('','#2'):
            b.patch(dict(op='place',part=kind+suffix,position=[i*30,420 if suffix else 600]))
    for suffix,value in [('',25),('#2',75)]:
        b.patch(dict(op='adjust',part='POT'+suffix,value=value))
        b.patch(dict(op='adjust',part='KEY'+suffix,value=value//10))
        b.patch(dict(op='generator',part='GEN'+suffix,settings=dict(wave='Square',hz=value,duty=50,enabled=True)))
        b.patch(dict(op='add',a='POT'+suffix+'.OUT',b='DMM'+suffix+'.V'))
        b.patch(dict(op='add',a='G',b='DMM'+suffix+'.COM'))
    lab=b.lab()
    b.restore(dict(**lab,version=1,inputs={},esp=False,generator=lab['tools']['generator']))
    rt.control('reset')
    lab=rt.snapshot()['lab']
    assert lab['controls']['KEY#2']==7 and lab['controls']['KEY']==2
    assert lab['banks']['#2']['tools']['generator']['hz']==75
    assert lab['tools']['generator']['hz']==25
    assert lab['tools']['voltage']==pytest.approx(.825)
    assert lab['banks']['#2']['tools']['voltage']==pytest.approx(2.475)
