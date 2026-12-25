# 3D exercise form

Makes the figure and the movements the app shows for each exercise. Needs only Node 22.

- `node build.mjs` turns `moves.mjs` into `HealthyAthlete/Form3D/Forms.json` and `Forms.bin`. Run it after changing a movement; it reports hands or feet that can't reach.
- `node preview.mjs out.png [id…]` draws the start and end of each movement, without a Mac. `VIEWS=0,0.5,1`, `SIZE=400` and `YAW=90` change the picture.
- `node map.mjs out.png` draws the muscle groups on the body.
- `node makebody.mjs <folder>` remakes `Figure.bin` and `Figure.json` from MakeHuman's files. Only needed to change the body or the muscle borders in `muscles.mjs`.

`rig.mjs` places the body: a movement says where the hips, hands and feet are, and it works out the joints.

## The body

From [MakeHuman](https://github.com/makehumancommunity/makehuman), whose assets are CC0 (public domain). `makebody.mjs` uses these files from `makehuman/data`:

- `3dobjs/base.obj`
- `rigs/default.mhskel` and `rigs/default_weights.mhw`
- `targets/macrodetails/caucasian-male-young.target`
- `targets/macrodetails/universal-male-young-maxmuscle-averageweight.target`
- `targets/macrodetails/proportions/male-young-maxmuscle-averageweight-idealproportions.target`
