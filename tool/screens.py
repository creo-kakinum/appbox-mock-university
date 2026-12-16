"""Web版の主要画面のスクリーンショットを撮る（CIで実行。デザイン確認用）"""
import asyncio, functools, http.server, pathlib, shutil, sys, threading

from playwright.async_api import async_playwright

REPO = sys.argv[1]
site = pathlib.Path('site')
shutil.rmtree(site, ignore_errors=True)
shutil.copytree('build/web', site / REPO)
out = pathlib.Path('screens')
out.mkdir(exist_ok=True)

handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(site))
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 8080), handler)
threading.Thread(target=srv.serve_forever, daemon=True).start()

PHONE = dict(width=390, height=844)
DESK = dict(width=1366, height=860)
CASES = [
    ('01_login', '?view=student', PHONE),
    ('02_idcard', '?view=student&user=S26E2001', PHONE),
    ('03_idcard_low', '?view=student&user=S26E2002', PHONE),
    ('04_admin_login', '?view=admin', DESK),
    ('05_admin_dash', '?view=admin&user=kyomu@sakura.example', DESK),
    ('06_guardian', '?view=guardian&user=S26E2002', PHONE),
    ('07_panel', '?view=student&user=S26E2001&panel=1', PHONE),
    ('08_student_desk', '?view=student&user=S26E2001', DESK),
    ('09_teacher', '?view=student&user=kyoin@sakura.example', PHONE),
    ('10_affairs', '?view=student&user=gakusei@sakura.example', PHONE),
    ('11_staff', '?view=student&user=soumu@sakura.example', PHONE),
    ('12_opencampus', '?view=student&user=guest', PHONE),
]


async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch()
        for name, q, vp in CASES:
            ctx = await b.new_context(viewport=vp, device_scale_factor=2)
            pg = await ctx.new_page()
            await pg.goto(f'http://127.0.0.1:8080/{REPO}/{q}')
            await pg.wait_for_timeout(9000)
            await pg.screenshot(path=str(out / f'{name}.png'))
            await ctx.close()
        await b.close()


asyncio.run(main())
print('screens done')
