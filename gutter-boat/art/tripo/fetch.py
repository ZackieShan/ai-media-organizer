"""fetch.py <url file> <output path> : download one finished Tripo file with aiohttp, the library Tripo's own SDK uses."""
import asyncio, os, re, sys
import aiohttp

async def main() -> None:
    url = open(sys.argv[1]).read().strip()
    async with aiohttp.ClientSession(trust_env=True) as session:
        async with session.get(url, timeout=aiohttp.ClientTimeout(total=240)) as r:
            data = await r.read()
            if r.status == 200:
                open(sys.argv[2], "wb").write(data)
                print("HTTP 200", len(data), "bytes", r.headers.get("Content-Type"))
            else:
                body = data[:3000].decode("utf-8", "replace")
                print("HTTP", r.status, "server", r.headers.get("server"), re.findall(r"error code: \d+", body)[:1])

asyncio.run(main())
