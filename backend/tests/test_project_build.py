import pytest
from simulator.runtime import Runtime
from simulator.server import create_app

@pytest.fixture
def client():
    runtime = Runtime(start_worker=False)
    try:
        yield create_app(runtime).test_client()
    finally:
        runtime.close()

def test_build_and_run_project(client):
    files = {
        'src/main.c': '#include "api.h"\nint main(void){ tick(); for(;;){} }',
        'include/api.h': 'void tick(void);',
        'drivers/a/io.c': '#include "api.h"\nvoid tick(void){}',
        'drivers/b/io.c': 'int other(void){return 1;}',
    }
    def build():
        return client.post('/api/compile', json={'files': files})
    result = build()
    assert result.status_code == 200, result.json
    assert result.json['hex']
    assert client.post('/api/control', json={'action':'run'}).status_code == 200
    files['drivers/a/io.c'] = 'int broken( {'
    error = build()
    assert error.status_code == 400 and 'io.c' in error.json['error']
    del files['drivers/a/io.c']
    error = build()
    assert error.status_code == 400 and 'tick' in error.json['error']

@pytest.mark.parametrize('name', ['../escape.c', '/abs.c', 'C:/abs.c', 'only.h', 'a.exe'])
def test_invalid_project(client, name):
    assert client.post('/api/compile', json={'files':{name:'int x;'}}).status_code == 400
