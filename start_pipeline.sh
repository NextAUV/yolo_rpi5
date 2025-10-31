#!/bin/bash

# --- Configuration (Verify these are correct for your system) ---
CONTAINER_NAME="yolo_running_final" 
PI_IP="10.7.2.118"
WIDTH=640
HEIGHT=480

# --- START: Added to ensure container is running ---
echo "--- Ensuring Docker container is running ---"
# Attempt to start the container. If it's already running, this command does nothing.
docker start $CONTAINER_NAME || (echo "ERROR: Could not start container $CONTAINER_NAME. Exiting." && exit 1)
# --- END: Added to ensure container is running ---

# --- Function to check and terminate screen sessions ---
check_and_kill() {
    if screen -ls | grep -q "$1"; then
        echo "Terminating existing screen session: $1"
        screen -S "$1" -X quit
        sleep 1
    fi
}

# --- 1. Initial Setup: Create V4L2 Loopback Device ---
echo "--- 1. Setting up V4L2 Loopback Device ---"
sudo modprobe v4l2loopback devices=1 video_nr=10 card_label="PiCam_Loopback" exclusive_caps=1 || true

if [ ! -e /dev/video10 ]; then
    echo "ERROR: /dev/video10 did not appear. Aborting."
    exit 1
fi

# --- 2. Clean up old screen sessions (Prevents Bind Errors) ---
check_and_kill "T_HOST_STREAM"
check_and_kill "T_V4L2_NODE"
check_and_kill "T_YOLO_NODE"
check_and_kill "T_FOXGLOVE"

echo "--- 3. Launching Pipeline Components (in detached screen sessions) ---"
sleep 2

# --- Terminal A: Host Camera Stream (Must be first) ---
COMMAND_A="rpicam-vid -t 0 --width $WIDTH --height $HEIGHT --codec yuv420 -o - | ffmpeg -f rawvideo -pix_fmt yuv420p -s ${WIDTH}x${HEIGHT} -i - -f v4l2 -pix_fmt yuyv422 /dev/video10"
screen -dmS T_HOST_STREAM bash -c "echo 'Running T_HOST_STREAM...'; $COMMAND_A"
echo "  [OK] Terminal A (Host Stream) launched in screen: T_HOST_STREAM"

sleep 5 # Give stream time to start

# --- Terminal B: V4L2 ROS Camera Node ---
COMMAND_B="source /opt/ros/jazzy/setup.bash && ros2 run v4l2_camera v4l2_camera_node --ros-args -p video_device:=\"/dev/video10\" -p pixel_format:=\"YUYV\" -p output_encoding:=\"rgb8\" -p frame_rate:=30.0 -p n_buffers:=1 -r image:=/camera/image_raw"
screen -dmS T_V4L2_NODE docker exec -it $CONTAINER_NAME bash -c "echo 'Running T_V4L2_NODE...'; $COMMAND_B"
echo "  [OK] Terminal B (V4L2 Node) launched in screen: T_V4L2_NODE"

sleep 3

# --- Terminal C: YOLO Detector Node ---
COMMAND_C="source /opt/ros/jazzy/setup.bash && source /yolo_ros_ws/install/setup.bash && /yolo_ros_ws/install/yolomodel/bin/yolo_detector_node --ros-args -r image_in:=/camera/image_raw"
screen -dmS T_YOLO_NODE docker exec -it $CONTAINER_NAME bash -c "echo 'Running T_YOLO_NODE...'; $COMMAND_C"
echo "  [OK] Terminal C (YOLO Node) launched in screen: T_YOLO_NODE"

sleep 3

# --- Terminal D: Foxglove Bridge ---
COMMAND_D="source /opt/ros/jazzy/setup.bash && ros2 run foxglove_bridge foxglove_bridge --ros-args -p address:=$PI_IP -p port:=8766 -p max_qos_depth:=1"
screen -dmS T_FOXGLOVE docker exec -it $CONTAINER_NAME bash -c "echo 'Running T_FOXGLOVE...'; $COMMAND_D"
echo "  [OK] Terminal D (Foxglove Bridge) launched in screen: T_FOXGLOVE"

echo " "
echo "--- Pipeline Successfully Launched! ---"
echo "Connect to Foxglove Studio at: ws://$PI_IP:8766"
echo "To check logs, use: screen -r [T_HOST_STREAM | T_YOLO_NODE | etc.]"
