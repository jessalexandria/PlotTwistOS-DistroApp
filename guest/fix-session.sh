#!/bin/bash
# repairs a guest whose first install landed partially: writes
# the session pieces, clones the shell, installs it, and
# restarts the session service a few seconds after this
# script exits (the restart kills the terminal it runs in)
set -e

mkdir -p /home/plot/.config/labwc
cat > /home/plot/.config/labwc/autostart <<'A'
/usr/bin/pipewire &
/usr/local/bin/plot-twist &
A
chmod 755 /home/plot/.config/labwc/autostart
chown -R plot:plot /home/plot/.config

cat > /usr/local/bin/plot-twist <<'B'
#!/bin/bash
# the shell. if it dies it comes back, the desktop is never
# an empty compositor
cd /opt/PlotTwistOS || exit 1
while true; do
  # ubuntu restricts unprivileged user namespaces, so
  # electron's sandbox cannot start here
  ./node_modules/.bin/electron . --no-sandbox --ozone-platform=wayland --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader
  sleep 2
done
B
chmod 755 /usr/local/bin/plot-twist

if ! command -v npm >/dev/null 2>&1; then
  curl -fsSL https://deb.nodesource.com/setup_24.x | bash -
  apt-get install -y nodejs
fi

if [ ! -d /opt/PlotTwistOS ]; then
  git clone https://github.com/jessalexandria/PlotTwistOS.git /opt/PlotTwistOS
else
  git -C /opt/PlotTwistOS pull --ff-only || true
fi
cd /opt/PlotTwistOS && npm install
chown -R plot:plot /opt/PlotTwistOS /home/plot

systemd-run --on-active=3 /usr/bin/systemctl restart plot-twist-session.service
echo "session restarts in 3 seconds"
