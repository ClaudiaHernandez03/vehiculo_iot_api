# Procedimiento Seguro de Migración y Reversión del Catálogo v2 (RDS MySQL 8)

## 1. Respaldo previo obligatorio

1. Detener la API FastAPI antes de respaldar y migrar:
   - Linux (`systemd`): `sudo systemctl stop vehiculo_iot_api`
   - Windows (`NSSM`): `nssm stop VehiculoIoTAPI`

2. Generar respaldo completo con `mysqldump` (estructura, datos, rutinas y triggers):
   ```bash
   mysqldump -h <HOST_RDS> -u <USUARIO_RDS> -p \
     --routines --triggers --single-transaction --set-gtid-purged=OFF \
     vehiculo_iot > respaldo_pre_etapa2_$(date +%F_%H%M).sql
   ```

3. Verificar el archivo de respaldo:
   ```bash
   ls -lh respaldo_pre_etapa2_*.sql
   grep -E "CREATE TABLE|CREATE PROCEDURE|INSERT INTO" respaldo_pre_etapa2_*.sql | head -n 30
   ```

---

## 2. Ejecución desde EC2

1. Ejecutar la migración transaccional v1 → v2:
   ```bash
   mysql -h <HOST_RDS> -u <USUARIO_RDS> -p vehiculo_iot < sql/05_migracion_catalogo_ids_v2.sql
   ```
   *(Valida FKs con `ON UPDATE CASCADE`, bloquea filas con `FOR UPDATE`, verifica catálogo v1, remapea `1..12`, conserva `DETENER` en `13`/`codigo=0` y valida conteos antes de `COMMIT`).*

2. Actualizar descripción de permisos del rol `INVITADO` (#103):
   ```bash
   mysql -h <HOST_RDS> -u <USUARIO_RDS> -p vehiculo_iot < sql/07_actualizar_permisos_invitado_v2.sql
   ```
   *(Solo modifica si el texto coincide exactamente con la semilla v1; de lo contrario, conserva los permisos actuales).*

3. Reactivar la API y verificar:
   - Linux: `sudo systemctl start vehiculo_iot_api`
   - Windows: `nssm start VehiculoIoTAPI`
   - Confirmar `GET https://vehiculo-iot-api.duckdns.org/api/vehiculos/1/comandos` (`1..12` + `13` con `codigo: 0`).

---

## 3. Rollback

1. Detener la API (`systemctl stop` / `nssm stop`).
2. Ejecutar la reversión transaccional v2 → v1:
   ```bash
   mysql -h <HOST_RDS> -u <USUARIO_RDS> -p vehiculo_iot < sql/06_rollback_catalogo_ids_v1.sql
   ```
   O restaurar el respaldo completo:
   ```bash
   mysql -h <HOST_RDS> -u <USUARIO_RDS> -p vehiculo_iot < respaldo_pre_etapa2_YYYY-MM-DD_HHMM.sql
   ```
3. Reactivar la API y verificar `GET /api/vehiculos/1/comandos`.
