#!/bin/bash

# ================= CONFIGURATION =================
FPS=${FPS:-12}

# FORCE PNG MODE
EXPORT_MODE="png"

# Zoom 1 = Blurry text (Too low)
# Zoom 2 = ~1000 KB/frame Crisp HD text (Perfect balance of size/speed)
# Zoom 3 = ~2200 KB/frame (Sharp 1440p-ish)
# Zoom 4 = ~4000 KB/frame (Overkill, 4x file size, slow)
ZOOM=3
# =================================================

echo "==================================================="
echo "SWF Converter (Optimized PNG Mode)"
echo "Target FPS: $FPS"
echo "Zoom Level: $ZOOM"
echo "==================================================="

shopt -s nullglob
files=(*.swf)

if [ ${#files[@]} -eq 0 ]; then
    echo "No .swf files found in /data folder!"
    exit 0
fi

for swf in "${files[@]}"; do
    if [[ "$swf" == "clean_"* ]]; then continue; fi

    base_name=$(basename "$swf" .swf)
    xml_file="temp_${base_name}.xml"
    clean_swf="clean_${base_name}.swf"
    output_mp4="${base_name}.mp4"
    temp_dir="temp_${base_name}"

    echo "PROCESSING: $swf"

    # ---------------------------------------------------------
    # STEP 1: Clean Popups (Python)
    # ---------------------------------------------------------
    echo "  -> [1/4] Cleaning XML..."
    swfmill swf2xml "$swf" "$xml_file"

    cat <<EOF > clean_xml.py
import xml.etree.ElementTree as ET
import sys
try:
    tree = ET.parse("$xml_file")
    root = tree.getroot()
    for child in list(root):
        def clean(elem):
            for sub in list(elem):
                remove = False
                if sub.tag in ['DefineButton2', 'DefineButton']: remove = True
                if sub.tag in ['PlaceObject2', 'PlaceObject3']:
                    name = sub.get('name', '')
                    if name.startswith('w') and name[1:].isdigit(): remove = True
                if remove: elem.remove(sub)
                else: clean(sub)
        clean(child)
    tree.write("$xml_file", encoding='UTF-8', xml_declaration=True)
except Exception as e:
    sys.exit(1)
EOF
    python3 clean_xml.py && rm clean_xml.py
    swfmill xml2swf "$xml_file" "$clean_swf" && rm "$xml_file"

    # ---------------------------------------------------------
    # STEP 2: Extract Assets (PNG ZOOM 2)
    # ---------------------------------------------------------
    mkdir -p "$temp_dir/frames"
    mkdir -p "$temp_dir/audio"

    echo "  -> [2/4] Extracting PNG Frames (Zoom $ZOOM)..."
    ffdec -zoom "$ZOOM" -export frame "$temp_dir/frames" "$clean_swf" > /dev/null 2>&1

    echo "  -> [3/4] Extracting Audio..."
    ffdec -export sound "$temp_dir/audio" "$clean_swf" > /dev/null 2>&1

    # ---------------------------------------------------------
    # STEP 3: Encode MP4
    # ---------------------------------------------------------
    echo "  -> [4/4] Encoding MP4..."
    #audio_file=$(ls -S "$temp_dir/audio"/*.mp3 2>/dev/null | head -n 1)
    # Look for MP3, FLV, or WAV
    audio_file=$(ls -S "$temp_dir/audio"/*.{mp3,flv,wav} 2>/dev/null | head -n 1)

    if [ -n "$audio_file" ]; then
        echo "  -> with audio found"
        ffmpeg -y -framerate "$FPS" \
            -i "$temp_dir/frames/%d.png" \
            -i "$audio_file" \
            -c:v libx264 -pix_fmt yuv420p \
            -c:a aac -b:a 192k \
            -shortest \
            "$output_mp4" > /dev/null 2>&1
    else
        echo "  -> without audio found"
        ffmpeg -y -framerate "$FPS" \
            -i "$temp_dir/frames/%d.png" \
            -c:v libx264 -pix_fmt yuv420p \
            "$output_mp4" > /dev/null 2>&1
    fi

    # Cleanup
    #rm -rf "$temp_dir"
    #rm "$clean_swf"

    echo "  -> DONE! Saved as $output_mp4"
    echo "---------------------------------------------------"
done
