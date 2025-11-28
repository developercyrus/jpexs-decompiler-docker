#!/bin/bash

# ================= CONFIGURATION =================
FPS=${FPS:-12}
EXPORT_MODE="png"
ZOOM=3
# =================================================

echo "==================================================="
echo "SWF Converter (Deep Recursive Cleaning)"
echo "Target FPS: $FPS | Zoom: $ZOOM"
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
    # STEP 1: Deep Logic Cleaning (Python)
    # ---------------------------------------------------------
    echo "  -> [1/4] Analyzing and cleaning XML structure..."
    swfmill swf2xml "$swf" "$xml_file"

    cat <<EOF > clean_xml.py
import xml.etree.ElementTree as ET
import sys

try:
    # 1. Read XML safely
    with open("$xml_file", "r", encoding="utf-8", errors="ignore") as f:
        xml_content = f.read()
    root = ET.fromstring(xml_content)

    # 2. Identify ALL Interactive Objects (Buttons)
    bad_ids = set()
    for elem in root.iter():
        if elem.tag in ['DefineButton', 'DefineButton2']:
            oid = elem.get('objectID')
            if oid: bad_ids.add(oid)
            
    print(f"   Found {len(bad_ids)} interactive buttons.")

    # 3. Identify Containers (Sprites) that hold those buttons
    #    (This catches the Popup Window itself, which holds the button + blue box)
    found_new = True
    while found_new:
        found_new = False
        for sprite in root.iter('DefineSprite'):
            sprite_id = sprite.get('objectID')
            if sprite_id in bad_ids: continue # Already marked
            
            # Check if this sprite contains any bad IDs
            for sub in sprite.iter():
                if sub.tag in ['PlaceObject', 'PlaceObject2', 'PlaceObject3']:
                    if sub.get('objectID') in bad_ids:
                        bad_ids.add(sprite_id)
                        found_new = True
                        break

    print(f"   Marked {len(bad_ids)} objects for removal (Buttons + Containers).")

    # 4. Cleaning Function
    def clean_tree(element):
        # Iterate over copy of children to safely remove while looping
        for child in list(element):
            remove = False
            
            # Condition A: It is a definition of a Bad ID
            if child.get('objectID') in bad_ids:
                remove = True
            
            # Condition B: It places a Bad ID on stage
            if child.tag in ['PlaceObject', 'PlaceObject2', 'PlaceObject3']:
                if child.get('objectID') in bad_ids:
                    remove = True
                
                # Condition C: Name-based fallback (w1, w2...)
                name = child.get('name', '')
                if name.lower().startswith('w') and name[1:].isdigit():
                    remove = True

            if remove:
                element.remove(child)
            else:
                # Recurse deeper
                clean_tree(child)

    # Execute Clean
    clean_tree(root)
    
    # Save
    tree = ET.ElementTree(root)
    tree.write("$xml_file", encoding='UTF-8', xml_declaration=True)

except Exception as e:
    print(f"Error in Python cleaner: {e}")
    sys.exit(1)
EOF
    
    python3 clean_xml.py && rm clean_xml.py
    swfmill xml2swf "$xml_file" "$clean_swf"
    # rm "$xml_file" # Keep commented out if you want to debug XML later

    # ---------------------------------------------------------
    # STEP 2: Extract Assets
    # ---------------------------------------------------------
    mkdir -p "$temp_dir/frames"
    mkdir -p "$temp_dir/audio"

    echo "  -> [2/4] Extracting Frames (Zoom $ZOOM)..."
    ffdec -zoom "$ZOOM" -export frame "$temp_dir/frames" "$clean_swf" > /dev/null 2>&1

    echo "  -> [3/4] Extracting Audio..."
    ffdec -export sound "$temp_dir/audio" "$clean_swf" > /dev/null 2>&1

    # ---------------------------------------------------------
    # STEP 3: Encode MP4
    # ---------------------------------------------------------
    echo "  -> [4/4] Encoding MP4..."
    audio_file=$(ls -S "$temp_dir/audio"/*.{mp3,flv,wav} 2>/dev/null | head -n 1)

    if [ -n "$audio_file" ]; then
        echo "     (Audio Source: $audio_file)"
        ffmpeg -y -framerate "$FPS" \
            -i "$temp_dir/frames/%d.png" \
            -i "$audio_file" \
            -c:v libx264 -pix_fmt yuv420p \
            -c:a aac -b:a 192k \
            -shortest \
            "$output_mp4" > /dev/null 2>&1
    else
        echo "     (No Audio found, creating silent video)"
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
