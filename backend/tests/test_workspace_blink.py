import time
import pytest
from simulator.runtime import Runtime
from simulator.server import create_app

from pathlib import Path

BLINK = (Path(__file__).parents[1]/'examples/P129_Blink/main.c').read_text()

@pytest.mark.parametrize("payload", [{"source":BLINK},{"files":{"src/main.c":BLINK}}])
def test_blink(payload):
    rt=Runtime(board_model="om11043")
    try:
        client=create_app(rt).test_client()
        for patch in [dict(op='place',part='LED',position=[236,4]),
                      dict(op='add',a='P1.29',b='LED.IN'),
                      dict(op='place',part='LED',position=[-157,574])]:
            assert client.post('/api/lab',json=patch).status_code==200
        result=client.post("/api/compile",json=payload)
        assert result.status_code==200,result.json
        rt.control("run")
        states=[]
        deadline=time.monotonic()+3
        while time.monotonic()<deadline:
            data=rt.snapshot()
            assert data['lab']['parts']['LED']==[-157,574]
            level=data['lab']['levels']['LED.IN']
            if level is not None:
                assert level == (int(data['gpio'][1]['value'],16)>>29)&1
            if level is not None and (not states or states[-1]!=level):
                states.append(level)
            if len(states)>=3: break
            time.sleep(.015)
        assert len(states)>=3,(states,data["status"],data.get("error"),data["leds"])
    finally:
        rt.close()

def test_esp_opt_in():
    rt=Runtime(start_worker=False, board_model="om11043")
    try:
        assert not rt.snapshot()["uart1"]["espEnabled"]
        rt.compile('#include "sim_esp8266.h"\n'+BLINK)
        assert rt.snapshot()["uart1"]["espEnabled"]
        rt.compile_project({"main.c":BLINK})
        assert not rt.snapshot()["uart1"]["espEnabled"]
    finally:
        rt.close()

def test_direct_gpio_and_saved_positions():
    rt = Runtime(start_worker=False, board_model='om11043')
    try:
        board = rt.machine.board
        board.patch(dict(op='place',part='LED',position=[78, 504]))
        board.patch(dict(op='add',a='V',b='P1.29'))
        board.patch(dict(op='add',a='LED.IN',b='P1.29'))
        assert rt.machine.gpio_value(1) & (1<<29)
        assert board.lab()['levels']['LED.IN']==1
        board.patch(dict(op='add',a='P0.9',b='G'))
        assert board.lab()['levels']['P5']==0
        config=dict(version=1,parts=board.parts,wires=board.wires,switches=board.switches,
                    inputs={},generator=board.lab()['tools']['generator'],esp=False)
        board.patch(dict(op='restore',config=config))
        restored=rt.machine.board
        assert restored.parts=={'LED':[78,504]}
        assert restored.lab()['levels']['LED.IN']==1
        restored.patch(dict(op='detach',part='LED'))
        assert 'LED.IN' not in restored.lab()['levels']
        with pytest.raises(ValueError):
            restored.patch(dict(op='add',a='P5.0',b='V'))
    finally:
        rt.close()
