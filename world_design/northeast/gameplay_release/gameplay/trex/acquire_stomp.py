"""Fetch openly licensed exact Freesound preview if exposed without login.
Never claim fallback is a downloaded recording."""
import html,re,urllib.request,pathlib,subprocess,json
URL="https://freesound.org/people/theguitarmanjp/sounds/385013/"
out=pathlib.Path("gameplay/trex/assets");out.mkdir(parents=True,exist_ok=True)
def fetch(url):
    with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":"Mozilla/5.0"}),timeout=20) as r:return r.read()
try:
    links=[]
    for page_url in (URL,"https://freesound.org/embed/sound/iframe/385013/simple/medium/"):
        try:
            page=html.unescape(fetch(page_url).decode("utf-8","replace")).replace("\\/","/")
            links.extend(re.findall(r'(?:https?:)?//[^\s"\'<>]+/previews/385/385013_+[^\s"\'<>]+\.mp3',page))
        except Exception as e:
            print("TREX_STOMP_SOURCE_UNAVAILABLE",e)
    assert links,"No public preview in source page or embed"
    url=next((s for s in links if "-hq" in s),links[0])
    if url.startswith("//"):url="https:"+url
    raw=out/"stomp_source.mp3";raw.write_bytes(fetch(url))
    # Choose strongest isolated impact using transient onset from 24 kHz mono PCM.
    import struct,math
    pcm=subprocess.check_output(["ffmpeg","-v","error","-i",str(raw),"-ac","1","-ar","24000","-f","s16le","-"])
    samples=struct.unpack("<"+"h"*(len(pcm)//2),pcm)
    hop=240
    energy=[math.sqrt(sum(v*v for v in samples[i:i+hop])/hop) for i in range(0,len(samples)-hop,hop)]
    peak=max(range(len(energy)),key=lambda i:energy[i])
    threshold=energy[peak]*.12
    onset=peak
    while onset>0 and peak-onset<22 and energy[onset]>threshold:onset-=1
    start=max(0,(onset-1)*.01)
    subprocess.run(["ffmpeg","-y","-v","error","-ss",str(start),"-i",str(raw),"-t",".47","-ac","1","-ar","24000","-af","highpass=f=30,bass=g=4:f=90,afade=t=out:st=0.35:d=0.12,alimiter=limit=0.8","-c:a","pcm_s16le",str(out/"stomp.wav")],check=True)
    raw.unlink()
    (out/"STOMP_SOURCE.json").write_text(json.dumps({"source":URL,"creator":"theguitarmanjp / John J Powers","license":"CC BY 4.0","preview":url,"start_s":start,"modified":"isolated, bass EQ, fade"},indent=2))
    print("TREX_STOMP_DOWNLOADED",url)
except Exception as e:
    (out/"STOMP_SOURCE.json").write_text(json.dumps({"source":"procedural impact fallback","candidate":URL,"reason":str(e)},indent=2))
    print("TREX_STOMP_FALLBACK",e)
