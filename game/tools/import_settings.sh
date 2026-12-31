#!/bin/sh
# Import settings Godot cannot guess: keep the wear map's fourth channel as data, compress well, use our own far versions.
# Run after a new tank was imported once:  sh tools/import_settings.sh assets/<tank>
for f in "$1"/*_wear*.png.import "$1"/*_normal*.png.import "$1"/paint/*.png.import; do
  sed -i 's/^compress\/mode=.*/compress\/mode=2/; s/^compress\/high_quality=.*/compress\/high_quality=true/; s/^mipmaps\/generate=.*/mipmaps\/generate=true/; s/^detect_3d\/compress_to=.*/detect_3d\/compress_to=0/' "$f"
done
sed -i 's/^process\/fix_alpha_border=.*/process\/fix_alpha_border=false/' "$1"/*_wear*.png.import
sed -i 's/^compress\/normal_map=.*/compress\/normal_map=1/' "$1"/*_normal*.png.import
sed -i 's/^meshes\/generate_lods=.*/meshes\/generate_lods=false/; s/^meshes\/force_disable_compression=.*/meshes\/force_disable_compression=true/' "$1"/*.glb.import
