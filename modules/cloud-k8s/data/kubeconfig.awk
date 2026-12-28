/^[[:space:]]*auth-provider:/ { provider = 4; next }
provider > 0 {
  provider--
  if ($0 ~ /^[[:space:]]*name:[[:space:]]*["']?azure["']?[[:space:]]*$/) azure = 1
  if ($0 ~ /^[[:space:]]*name:[[:space:]]*["']?gcp["']?[[:space:]]*$/) gcp = 1
}
/^[[:space:]]*-[[:space:]]*["']?devicecode["']?[[:space:]]*$/ { devicecode = 1 }
/^[[:space:]]*-[[:space:]]*context:/ { contexts++ }
END { printf "%d %d %d %d\n", azure, gcp, devicecode, contexts }
