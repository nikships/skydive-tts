import base64
import json
import os
from queue import Queue
import re
import sys
from textwrap import wrap
from threading import Event, Thread
import traceback

# Keep library diagnostics out of the line-oriented status channel.
channel = sys.stdout
sys.stdout = sys.stderr
os.environ["HF_HUB_OFFLINE"] = "1"

import mlx.core as mx
import numpy as np
from mlx_audio.tts.utils import load_model


def report(status):
    print(status, file=channel, flush=True)


def read_commands(jobs):
    cancelled = Event()
    for line in sys.stdin:
        text = json.loads(line)
        if text is None:
            cancelled.set()
            cancelled = Event()
        else:
            jobs.put((text, cancelled))
    cancelled.set()
    jobs.put(None)


def paragraphs(text):
    for line in text.splitlines():
        yield from wrap(line, width=400, break_on_hyphens=False)


def sentences(text):
    # Kokoro's peak memory grows with the length of each piece it synthesizes.
    for line in text.splitlines():
        for sentence in re.split(r"(?<=[.!?;:])\s+", line):
            yield from wrap(sentence, width=150, break_on_hyphens=False)


def boost(samples):
    return 0.84 * np.tanh(3.5 * samples)


def voxtral():
    mx.set_cache_limit(256 * 1024 * 1024)
    model = load_model("mlx-community/Voxtral-4B-TTS-2603-mlx-6bit")

    def generate(text):
        return model.generate(
            text=text, voice="casual_male", stream=True, streaming_interval=0.64,
            max_tokens=900, verbose=False,
        )

    return generate, paragraphs, boost


def kokoro():
    mx.set_cache_limit(64 * 1024 * 1024)
    model = load_model("mlx-community/Kokoro-82M-bf16")

    def generate(text):
        return model.generate(text=text, voice="af_heart", lang_code="a", verbose=False)

    return generate, sentences, lambda samples: samples


def stream(engine, text, cancelled):
    generate, split, level = engine
    emitted = False
    for part in split(text):
        if cancelled.is_set():
            return
        for chunk in generate(part):
            samples = np.asarray(chunk.audio, dtype=np.float32).reshape(-1)
            audio = level(samples)
            # The app queues a few pieces at a time, so keep each one short.
            for start in range(0, audio.size, 15360):
                if cancelled.is_set():
                    return
                report("pcm:" + base64.b64encode(audio[start:start + 15360]).decode("ascii"))
                emitted = True
    if not emitted:
        raise RuntimeError("No speech generated")


def main():
    jobs = Queue()
    Thread(target=read_commands, args=(jobs,), daemon=True).start()
    engine = kokoro() if sys.argv[1:] == ["kokoro"] else voxtral()
    # Compile the decoder before the first request.
    warmup = engine[0]("Hello.")
    next(warmup)
    warmup.close()
    report("ready")
    while (job := jobs.get()) is not None:
        try:
            stream(engine, *job)
            report("done")
        except Exception:
            traceback.print_exc()
            report("error")


if __name__ == "__main__":
    main()
