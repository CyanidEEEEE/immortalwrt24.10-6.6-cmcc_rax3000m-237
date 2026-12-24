#!/bin/bash
set -e

# 1. Set default LAN IP to 192.168.212.1
sed -i 's/192.168.1.1/192.168.212.1/g' package/base-files/files/bin/config_generate

# 2. Set default LuCI theme to Argon
sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile

# 3. Default firewall fullcone=0 (avoids legacy nft-fullcone + Linux 6.12 MTK HNAT deadlock;
#    kmod-nft-fullcone stays compiled in so LuCI can still toggle FullCone on demand)
FW4_FC_PATCH="package/network/config/firewall4/patches/001-firewall4-add-support-for-fullcone-nat.patch"
if [ -f "$FW4_FC_PATCH" ]; then
	sed -i -E 's/^(\+[[:space:]]*option fullcone[[:space:]]*)1$/\10/' "$FW4_FC_PATCH"
	grep -qE '^\+[[:space:]]*option fullcone[[:space:]]*0$' "$FW4_FC_PATCH"
fi
FW3_CFG="package/network/config/firewall/files/firewall.config"
if [ -f "$FW3_CFG" ]; then
	sed -i -E 's/^([[:space:]]*option fullcone[[:space:]]*)1$/\10/' "$FW3_CFG"
fi

# 4. Patch native OpenList init script to emit UCI-controlled "ftp" (:5221) & "sftp" (:5222) blocks
OPENLIST_INIT="feeds/packages/net/openlist/files/openlist.init"
if [ -f "$OPENLIST_INIT" ] && ! grep -q 'json_add_object "ftp"' "$OPENLIST_INIT"; then
	awk '
	/json_dump > "\$CONF_DIR\/config.json"/ {
		print "\tjson_add_object \"ftp\""
		print "\t\tuci_json_add_boolean \"enable\" \"ftp_enable\" \"0\""
		print "\t\tuci_json_add_string \"listen\" \"ftp_listen\" \":5221\""
		print "\t\tuci_json_add_int \"find_pasv_port_attempts\" \"ftp_find_pasv_port_attempts\" \"50\""
		print "\t\tuci_json_add_boolean \"active_transfer_port_non_20\" \"ftp_active_transfer_port_non_20\" \"0\""
		print "\t\tuci_json_add_int \"idle_timeout\" \"ftp_idle_timeout\" \"900\""
		print "\t\tuci_json_add_int \"connection_timeout\" \"ftp_connection_timeout\" \"900\""
		print "\t\tuci_json_add_boolean \"disable_active_mode\" \"ftp_disable_active_mode\" \"0\""
		print "\t\tuci_json_add_boolean \"default_transfer_binary\" \"ftp_default_transfer_binary\" \"0\""
		print "\t\tuci_json_add_boolean \"enable_active_conn_ip_check\" \"ftp_enable_active_conn_ip_check\" \"0\""
		print "\t\tuci_json_add_boolean \"enable_pasv_conn_ip_check\" \"ftp_enable_pasv_conn_ip_check\" \"0\""
		print "\tjson_close_object"
		print "\tjson_add_object \"sftp\""
		print "\t\tuci_json_add_boolean \"enable\" \"sftp_enable\" \"0\""
		print "\t\tuci_json_add_string \"listen\" \"sftp_listen\" \":5222\""
		print "\tjson_close_object"
	}
	{ print }
	' "$OPENLIST_INIT" > "${OPENLIST_INIT}.tmp"
	sh -n "${OPENLIST_INIT}.tmp"
	mv "${OPENLIST_INIT}.tmp" "$OPENLIST_INIT"
	grep -q 'json_add_object "ftp"' "$OPENLIST_INIT"
fi

# 5. Patch mtwifi-cfg-ucode converter.uc so wpa_group_rekey=0 disables periodic Group Rekey
MTWIFI_CONVERTER="package/mtk/applications/mtwifi-cfg-ucode/files/usr/share/ucode/mtwifi/converter.uc"
if [ -f "$MTWIFI_CONVERTER" ] && grep -q 'set_token("RekeyMethod", "TIME");' "$MTWIFI_CONVERTER"; then
	awk '{
		if ($0 ~ /set_token\("RekeyMethod", "TIME"\);/) {
			sub(/set_token\("RekeyMethod", "TIME"\);/, "set_token(\"RekeyMethod\", (c.wpa_group_rekey == 0 || c.wpa_group_rekey == \"0\") ? \"DISABLE\" : \"TIME\");")
		}
		print
	}' "$MTWIFI_CONVERTER" > "${MTWIFI_CONVERTER}.tmp"
	mv "${MTWIFI_CONVERTER}.tmp" "$MTWIFI_CONVERTER"
	grep -q 'wpa_group_rekey == 0' "$MTWIFI_CONVERTER"
fi

# 6. Enable dual-core RPS for Ethernet GMACs & pppoe-wan in MT7981_whnat()
SMP_SH="package/mtk/applications/mtk-smp/files/smp.sh"
if [ -f "$SMP_SH" ]; then
	awk '
	/^MT7981_whnat\(\)/ { in_fn=1 }
	in_fn && /^\}/ { in_fn=0 }
	in_fn && $0 ~ /CPU1_RPS="                \$wifi1 \$wifi1_apcli0"/ {
		sub(/CPU1_RPS="                \$wifi1 \$wifi1_apcli0"/, "CPU1_RPS=\"$ethif1 $ethif2 $wifi1 $wifi1_apcli0\"")
	}
	in_fn && $0 ~ /CPU1_RPS="                \$wifi1 \$wifi2 \$wifi1_apcli0 \$wifi2_apcli0"/ {
		sub(/CPU1_RPS="                \$wifi1 \$wifi2 \$wifi1_apcli0 \$wifi2_apcli0"/, "CPU1_RPS=\"$ethif1 $ethif2 $wifi1 $wifi2 $wifi1_apcli0 $wifi2_apcli0\"")
	}
	in_fn && $0 ~ /CPU1_RPS="                \$wifi1 \$wifi2 \$wifi3 \$wifi1_apcli0 \$wifi2_apcli0 \$wifi3_apcli0"/ {
		sub(/CPU1_RPS="                \$wifi1 \$wifi2 \$wifi3 \$wifi1_apcli0 \$wifi2_apcli0 \$wifi3_apcli0"/, "CPU1_RPS=\"$ethif1 $ethif2 $wifi1 $wifi2 $wifi3 $wifi1_apcli0 $wifi2_apcli0 $wifi3_apcli0\"")
	}
	{ print }
	/^set_rps_cpus \$DEFAULT_RPS$/ {
		print "[ -f /sys/class/net/pppoe-wan/queues/rx-0/rps_cpus ] && echo 3 > /sys/class/net/pppoe-wan/queues/rx-0/rps_cpus"
	}
	' "$SMP_SH" > "${SMP_SH}.tmp"
	sh -n "${SMP_SH}.tmp"
	mv "${SMP_SH}.tmp" "$SMP_SH"
	chmod 755 "$SMP_SH"
	grep -qF 'CPU1_RPS="$ethif1 $ethif2 $wifi1 $wifi2 $wifi1_apcli0 $wifi2_apcli0"' "$SMP_SH"
	grep -qF 'pppoe-wan/queues/rx-0/rps_cpus' "$SMP_SH"
fi

# 7. Increase netdev backlog and RPS sock flow table for software forwarding stability
mkdir -p package/base-files/files/etc/sysctl.d
cat <<'EOF' > package/base-files/files/etc/sysctl.d/99-netdev-tuning.conf
net.core.netdev_max_backlog=4096
net.core.rps_sock_flow_entries=4096
EOF

# 8. Resolve bridge/VLAN lower physical ports for fw4 software flowtable (required on MTK 6.12)
FW4_SW_PATCH="package/network/config/firewall4/patches/900-fw4-sw-offload-resolve-lower-devices.patch"
if [ -d "package/network/config/firewall4/patches" ]; then
	cat <<'EOF' > "$FW4_SW_PATCH"
--- a/root/usr/share/ucode/fw4.uc
+++ b/root/usr/share/ucode/fw4.uc
@@ -565,12 +565,21 @@
 		let devices = this.resolve_hw_offload_devices();
 
 		if (!devices) {
+			let devstatus = {};
+			let bus = ubus.connect();
+
+			if (bus) {
+				devstatus = bus.call("network.device", "status") || {};
+				bus.disconnect();
+			}
+
 			devices = [];
 
 			for (let zone in this.zones())
 				for (let device in zone.related_physdevs)
-					if (fs.access(`/sys/class/net/${device}`))
-						push(devices, device);
+					for (let ldev in resolve_lower_devices(devstatus, device))
+						if (fs.access(`/sys/class/net/${ldev}`))
+							push(devices, ldev);
 
 			devices = sort(uniq(devices));
 		}
EOF
fi
