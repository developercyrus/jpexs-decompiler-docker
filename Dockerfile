FROM eclipse-temurin:11-jre

# Install Python3 along with other tools
RUN apt-get update && apt-get install -y \
    ffmpeg \
    wget \
    unzip \
    swfmill \
    python3 \
    libfreetype6 \
    fontconfig \
    libxext6 \
    libxrender1 \
    libxtst6 \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Install JPEXS
WORKDIR /opt/ffdec
RUN wget https://github.com/jindrapetrik/jpexs-decompiler/releases/download/version18.5.0/ffdec_18.5.0.zip \
    && unzip ffdec_18.5.0.zip \
    && rm ffdec_18.5.0.zip

# Setup FFDec shortcut
RUN echo '#!/bin/bash' > /usr/bin/ffdec && \
    echo 'java -jar /opt/ffdec/ffdec.jar "$@"' >> /usr/bin/ffdec && \
    chmod +x /usr/bin/ffdec

WORKDIR /app
COPY convert.sh /app/convert.sh
RUN chmod +x /app/convert.sh

WORKDIR /data
ENTRYPOINT ["/app/convert.sh"]
