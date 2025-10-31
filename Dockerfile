# Stage 1: Builder - Used to install all complex Python packages cleanly
FROM python:3.12-slim-bookworm AS builder

# 1. Update and install minimal build dependencies for packages like PyTorch/ultralytics
# NOTE: Removed 'libopencv-dev' as it's better installed in Stage 2 with the main ROS dependencies.
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    build-essential \
    libjpeg-dev \
    zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

# Install main Python packages (ultralytics, numpy, etc.)
WORKDIR /install/
RUN pip install --prefix=/usr/local --timeout 600 ultralytics "numpy<2"


# Stage 2: Final ROS Image - Minimal and Clean
FROM ros:jazzy-ros-base

# Use the desired workspace name
WORKDIR /yolo_ros_ws

# System Dependencies Installation Phase (ROS and Runtime)
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    # Standard ROS/Python tools
    python3-pip \
    python3-colcon-common-extensions \
    ros-jazzy-cv-bridge \
    ros-jazzy-rclcpp \
    ros-jazzy-rclpy \
    ros-jazzy-sensor-msgs \
    ros-jazzy-std-msgs \
    ros-jazzy-generate-parameter-library \   
    \
    # CRITICAL CAMERA DRIVER FIXES
    ros-jazzy-v4l2-camera \
    \
    # Core Libraries
    libjpeg-dev \
    zlib1g-dev \
    libopencv-dev \
    libboost-all-dev \
    libcap-dev \
    libcamera-dev \ 
    \
    # Clean up the apt cache in the same RUN command
    && rm -rf /var/lib/apt/lists/*

# ✅ Install Picamera2 via pip (since it's not available in apt for this base image)
RUN pip install picamera2 --break-system-packages --timeout 600

# Python Dependencies Copy Phase
COPY --from=builder /usr/local/lib/python3.12/site-packages /usr/local/lib/python3.12/site-packages

# Add Python packages to PYTHONPATH so 'ultralytics' can be found
ENV PYTHONPATH="/usr/local/lib/python3.12/site-packages:${PYTHONPATH}"

# Source and Build Phase
COPY src /yolo_ros_ws/src
RUN /bin/bash -c ". /opt/ros/jazzy/setup.bash && colcon build"

# Container Runtime Configuration
RUN echo "source /yolo_ros_ws/install/setup.bash" >> /ros_entrypoint.sh

ENTRYPOINT ["/ros_entrypoint.sh"]
CMD ["bash"]
