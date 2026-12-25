"""Builds the people of the valley from the downloaded source data. Three steps, each can run alone:

    tools/common/heavy.sh /opt/art/bin/python -I tools/humans/build_people.py models [name ...]
    tools/common/heavy.sh /opt/art/bin/python -I tools/humans/build_people.py clips
    tools/common/heavy.sh /opt/art/bin/python -I tools/humans/build_people.py export
    tools/common/heavy.sh "$GODOT" --headless --path . -s tools/humans/build_resources.gd

models: heads and outfits into tools/humans/_cache/models. clips: motion data. export: pictures into
textures/humans and one binary for build_resources.gd, which saves the Godot resources.

The movements of single figures (the player, drivers) are made apart from the crowd's:

    tools/common/heavy.sh /opt/art/bin/python -I tools/humans/build_people.py moves
    tools/common/heavy.sh "$GODOT" --headless --path . -s tools/humans/build_moves.gd
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def main():
    step, names = sys.argv[1], sys.argv[2:]
    if step == "models":
        from people import build, cast
        jobs = [("body", i) for i, s in enumerate(cast.BODIES)] + [("head", i) for i, s in enumerate(cast.HEADS)]
        if names:
            jobs = [(k, i) for k, i in jobs if (cast.BODIES if k == "body" else cast.HEADS)[i]["name"] in names]
        build.run(jobs)
    elif step == "clips":
        from people import clips
        clips.build()
    elif step == "moves":
        from people import export, moves
        moves.build()
        export.build_moves()
    elif step == "export":
        from people import export
        export.build()


if __name__ == "__main__":
    started = time.time()
    main()
    print("%.0f s" % (time.time() - started))
