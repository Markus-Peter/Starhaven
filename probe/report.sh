u=starhaven-provision-test-user
for i in $(seq 1 56); do
    s=$(systemctl is-active $u)
    [ "$s" = activating ] || break
    sleep 5
done
echo "waited $((i*5))s, $u: $s"
systemctl show $u -p ExecMainStartTimestamp -p ExecMainExitTimestamp -p ExecMainStatus -p Result
echo "--- unit journal"; journalctl -b -u $u --no-pager -o cat | tail -60
echo "--- processes of the unit"; systemd-cgls -u $u --no-pager 2>/dev/null | head -20
echo "--- home"; du -sh /var/home/starhaven 2>&1; find /var/home/starhaven | wc -l; du -sh /etc/skel; find /etc/skel | wc -l; du -sh /etc/skel/.[a-z]* /etc/skel/.local/* /etc/skel/.config/* 2>/dev/null | sort -rh | head -12
ls -la /var/home/starhaven/.local/state/omarchy/ /var/home/starhaven/.local/state/omarchy/done 2>&1 | head -30
cat /var/home/starhaven/.local/state/omarchy/current/theme.name 2>&1
sudo -u starhaven env HOME=/var/home/starhaven XDG_CURRENT_DESKTOP= xdg-mime query default x-scheme-handler/https 2>&1
echo "--- greetd"; sleep 15; systemctl is-active greetd; systemctl status greetd --no-pager -n 15 2>&1 | tail -22
journalctl -b -t omarchy-greeter --no-pager -o cat 2>&1 | tail -25
echo "--- gpu"; ls /dev/dri 2>&1
echo "--- flatpak"; flatpak remotes --system 2>&1; flatpak remote-ls --system flathub 2>&1 | head -3
echo "--- misc"; cat /proc/sys/kernel/hostname; localectl 2>&1 | head -5; systemctl --failed --no-pager --no-legend; journalctl -b -p err --no-pager -o cat 2>&1 | tail -25
echo "--- user omarchy logs"; tail -30 /var/log/omarchy-install.log 2>/dev/null; ls /var/log | head -30
