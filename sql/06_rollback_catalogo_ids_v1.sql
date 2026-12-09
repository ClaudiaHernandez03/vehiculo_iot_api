-- ============================================================================
-- ARCHIVO: 06_rollback_catalogo_ids_v1.sql
-- PROPÓSITO: Reversión transaccional y verificada del catálogo v2 -> v1
--            para el vehículo #1 en MySQL 8 / Amazon RDS (InnoDB).
-- ============================================================================

USE `vehiculo_iot`;

DROP PROCEDURE IF EXISTS `sp_tmp_rollback_catalogo_v1`;

DELIMITER $$

CREATE PROCEDURE `sp_tmp_rollback_catalogo_v1`()
BEGIN
  DECLARE v_db VARCHAR(64);
  DECLARE v_veh_exists INT DEFAULT 0;
  DECLARE v_fk_cascade_count INT DEFAULT 0;
  DECLARE v_fk_extra_count INT DEFAULT 0;
  DECLARE v_temp_occupied INT DEFAULT 0;
  DECLARE v_dest_occupied INT DEFAULT 0;
  DECLARE v_v2_valid_count INT DEFAULT 0;
  DECLARE v_v1_valid_count INT DEFAULT 0;
  DECLARE v_total_v2 INT DEFAULT 0;
  DECLARE v_updated_rows INT DEFAULT 0;
  DECLARE v_hist_before INT DEFAULT 0;
  DECLARE v_demo_before INT DEFAULT 0;
  DECLARE v_estado_before INT DEFAULT 0;
  DECLARE v_hist_after INT DEFAULT 0;
  DECLARE v_demo_after INT DEFAULT 0;
  DECLARE v_estado_after INT DEFAULT 0;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  -- 1. Verificar base de datos activa
  SELECT DATABASE() INTO v_db;
  IF v_db IS NULL OR v_db <> 'vehiculo_iot' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: La base de datos activa debe ser vehiculo_iot.';
  END IF;

  -- 2. Verificar las 3 FKs (tabla, restricción, columna local y referenciada) + ON UPDATE CASCADE
  SELECT COUNT(*) INTO v_fk_cascade_count
  FROM `information_schema`.`REFERENTIAL_CONSTRAINTS` rc
  INNER JOIN `information_schema`.`KEY_COLUMN_USAGE` kcu
    ON kcu.`CONSTRAINT_SCHEMA` = rc.`CONSTRAINT_SCHEMA`
   AND kcu.`TABLE_NAME` = rc.`TABLE_NAME`
   AND kcu.`CONSTRAINT_NAME` = rc.`CONSTRAINT_NAME`
  WHERE rc.`CONSTRAINT_SCHEMA` = 'vehiculo_iot'
    AND rc.`REFERENCED_TABLE_NAME` = 'comandos'
    AND rc.`UPDATE_RULE` = 'CASCADE'
    AND kcu.`COLUMN_NAME` = 'id_comando'
    AND kcu.`REFERENCED_TABLE_NAME` = 'comandos'
    AND kcu.`REFERENCED_COLUMN_NAME` = 'id_comando'
    AND (
      (rc.`TABLE_NAME` = 'estado_vehiculo' AND rc.`CONSTRAINT_NAME` = 'fk_estado_comando')
      OR (rc.`TABLE_NAME` = 'historial_comandos' AND rc.`CONSTRAINT_NAME` = 'fk_historial_comando')
      OR (rc.`TABLE_NAME` = 'demo_movimientos' AND rc.`CONSTRAINT_NAME` = 'fk_demomov_comando')
    );

  IF v_fk_cascade_count <> 3 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Alguna FK esperada sobre comandos.id_comando no existe o no tiene ON UPDATE CASCADE.';
  END IF;

  SELECT COUNT(*) INTO v_fk_extra_count
  FROM `information_schema`.`KEY_COLUMN_USAGE`
  WHERE `REFERENCED_TABLE_SCHEMA` = 'vehiculo_iot'
    AND `REFERENCED_TABLE_NAME` = 'comandos'
    AND `REFERENCED_COLUMN_NAME` = 'id_comando'
    AND `TABLE_NAME` NOT IN ('estado_vehiculo', 'historial_comandos', 'demo_movimientos');

  IF v_fk_extra_count > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Existen referencias adicionales a comandos.id_comando. Revise antes de revertir.';
  END IF;

  -- 3. Iniciar transacción y bloquear filas contra modificaciones concurrentes
  START TRANSACTION;

  SELECT COUNT(*) INTO v_veh_exists
  FROM `vehiculos`
  WHERE `id_vehiculo` = 1
  FOR UPDATE;

  IF v_veh_exists <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: No existe el vehículo id_vehiculo = 1.';
  END IF;

  SELECT COUNT(*) INTO v_temp_occupied
  FROM `comandos`
  WHERE `id_comando` BETWEEN 1001 AND 1012
  FOR UPDATE;

  IF v_temp_occupied > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Existen IDs temporales ocupados en el rango 1001..1012.';
  END IF;

  SELECT COUNT(*) INTO v_dest_occupied
  FROM `comandos`
  WHERE `id_comando` BETWEEN 1 AND 12
    AND `id_vehiculo` <> 1
  FOR UPDATE;

  IF v_dest_occupied > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Existen IDs de destino (1..12) ocupados por otro vehículo.';
  END IF;

  SELECT COUNT(*) INTO v_total_v2
  FROM `comandos`
  WHERE `id_vehiculo` = 1
  FOR UPDATE;

  IF v_total_v2 <> 13 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: El vehículo 1 no tiene exactamente 13 comandos.';
  END IF;

  -- 4. Verificar que el catálogo actual esté realmente en v2 (rechazar si sigue en v1)
  SELECT COUNT(*) INTO v_v2_valid_count
  FROM `comandos`
  WHERE `id_vehiculo` = 1
    AND (
      (`id_comando` = 1  AND `codigo` = 1  AND LOWER(TRIM(`nombre`)) = 'avanzar')
      OR (`id_comando` = 2  AND `codigo` = 2  AND LOWER(TRIM(`nombre`)) = 'retroceder')
      OR (`id_comando` = 3  AND `codigo` = 3  AND LOWER(TRIM(`nombre`)) = 'girar izquierda')
      OR (`id_comando` = 4  AND `codigo` = 4  AND LOWER(TRIM(`nombre`)) = 'girar derecha')
      OR (`id_comando` = 5  AND `codigo` = 5  AND LOWER(TRIM(`nombre`)) = 'mover brazo arriba')
      OR (`id_comando` = 6  AND `codigo` = 6  AND LOWER(TRIM(`nombre`)) = 'mover brazo abajo')
      OR (`id_comando` = 7  AND `codigo` = 7  AND LOWER(TRIM(`nombre`)) = 'girar torre izquierda')
      OR (`id_comando` = 8  AND `codigo` = 8  AND LOWER(TRIM(`nombre`)) = 'girar torre derecha')
      OR (`id_comando` = 9  AND `codigo` = 9  AND LOWER(TRIM(`nombre`)) = 'velocidad')
      OR (`id_comando` = 10 AND `codigo` = 10 AND LOWER(TRIM(`nombre`)) = 'luz')
      OR (`id_comando` = 11 AND `codigo` = 11 AND LOWER(TRIM(`nombre`)) = 'sonido')
      OR (`id_comando` = 12 AND `codigo` = 12 AND LOWER(TRIM(`nombre`)) = 'demo')
      OR (`id_comando` = 13 AND `codigo` = 0  AND LOWER(TRIM(`nombre`)) = 'detener')
    );

  IF v_v2_valid_count <> 13 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: El catálogo no corresponde a la versión v2. Rollback cancelado.';
  END IF;

  SELECT COUNT(*) INTO v_estado_before FROM `estado_vehiculo` WHERE `id_vehiculo` = 1;
  SELECT COUNT(*) INTO v_hist_before FROM `historial_comandos` WHERE `id_vehiculo` = 1;
  SELECT COUNT(*) INTO v_demo_before
  FROM `demo_movimientos` dm
  INNER JOIN `demos` d ON d.`id_demo` = dm.`id_demo`
  WHERE d.`id_vehiculo` = 1;

  -- 5. Fase 1: Desplazamiento temporal (+1000)
  UPDATE `comandos`
  SET `id_comando` = `id_comando` + 1000
  WHERE `id_vehiculo` = 1
    AND `id_comando` BETWEEN 1 AND 12;

  SET v_updated_rows = ROW_COUNT();
  IF v_updated_rows <> 12 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Fase 1 de rollback no actualizó exactamente 12 registros.';
  END IF;

  -- 6. Fase 2: Restauración al catálogo v1
  UPDATE `comandos` SET `id_comando` = 9,  `codigo` = 9  WHERE `id_vehiculo` = 1 AND `id_comando` = 1001;
  UPDATE `comandos` SET `id_comando` = 11, `codigo` = 11 WHERE `id_vehiculo` = 1 AND `id_comando` = 1002;
  UPDATE `comandos` SET `id_comando` = 2,  `codigo` = 2  WHERE `id_vehiculo` = 1 AND `id_comando` = 1003;
  UPDATE `comandos` SET `id_comando` = 4,  `codigo` = 4  WHERE `id_vehiculo` = 1 AND `id_comando` = 1004;
  UPDATE `comandos` SET `id_comando` = 1,  `codigo` = 1  WHERE `id_vehiculo` = 1 AND `id_comando` = 1005;
  UPDATE `comandos` SET `id_comando` = 3,  `codigo` = 3  WHERE `id_vehiculo` = 1 AND `id_comando` = 1006;
  UPDATE `comandos` SET `id_comando` = 10, `codigo` = 10 WHERE `id_vehiculo` = 1 AND `id_comando` = 1007;
  UPDATE `comandos` SET `id_comando` = 12, `codigo` = 12 WHERE `id_vehiculo` = 1 AND `id_comando` = 1008;
  UPDATE `comandos` SET `id_comando` = 5,  `codigo` = 5  WHERE `id_vehiculo` = 1 AND `id_comando` = 1009;
  UPDATE `comandos` SET `id_comando` = 8,  `codigo` = 8  WHERE `id_vehiculo` = 1 AND `id_comando` = 1010;
  UPDATE `comandos` SET `id_comando` = 6,  `codigo` = 6  WHERE `id_vehiculo` = 1 AND `id_comando` = 1011;
  UPDATE `comandos` SET `id_comando` = 7,  `codigo` = 7  WHERE `id_vehiculo` = 1 AND `id_comando` = 1012;

  -- 7. Fase 3: Verificación final antes de COMMIT
  SELECT COUNT(*) INTO v_temp_occupied
  FROM `comandos`
  WHERE `id_comando` BETWEEN 1001 AND 1012;

  IF v_temp_occupied <> 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Quedaron registros temporales sin restaurar en 1001..1012.';
  END IF;

  SELECT COUNT(*) INTO v_v1_valid_count
  FROM `comandos`
  WHERE `id_vehiculo` = 1
    AND (
      (`id_comando` = 1  AND `codigo` = 1  AND LOWER(TRIM(`nombre`)) = 'mover brazo arriba')
      OR (`id_comando` = 2  AND `codigo` = 2  AND LOWER(TRIM(`nombre`)) = 'girar izquierda')
      OR (`id_comando` = 3  AND `codigo` = 3  AND LOWER(TRIM(`nombre`)) = 'mover brazo abajo')
      OR (`id_comando` = 4  AND `codigo` = 4  AND LOWER(TRIM(`nombre`)) = 'girar derecha')
      OR (`id_comando` = 5  AND `codigo` = 5  AND LOWER(TRIM(`nombre`)) = 'velocidad')
      OR (`id_comando` = 6  AND `codigo` = 6  AND LOWER(TRIM(`nombre`)) = 'sonido')
      OR (`id_comando` = 7  AND `codigo` = 7  AND LOWER(TRIM(`nombre`)) = 'demo')
      OR (`id_comando` = 8  AND `codigo` = 8  AND LOWER(TRIM(`nombre`)) = 'luz')
      OR (`id_comando` = 9  AND `codigo` = 9  AND LOWER(TRIM(`nombre`)) = 'avanzar')
      OR (`id_comando` = 10 AND `codigo` = 10 AND LOWER(TRIM(`nombre`)) = 'girar torre izquierda')
      OR (`id_comando` = 11 AND `codigo` = 11 AND LOWER(TRIM(`nombre`)) = 'retroceder')
      OR (`id_comando` = 12 AND `codigo` = 12 AND LOWER(TRIM(`nombre`)) = 'girar torre derecha')
      OR (`id_comando` = 13 AND `codigo` = 0  AND LOWER(TRIM(`nombre`)) = 'detener')
    );

  IF v_v1_valid_count <> 13 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Verificación final v1 falló durante el rollback.';
  END IF;

  SELECT COUNT(*) INTO v_estado_after FROM `estado_vehiculo` WHERE `id_vehiculo` = 1;
  SELECT COUNT(*) INTO v_hist_after FROM `historial_comandos` WHERE `id_vehiculo` = 1;
  SELECT COUNT(*) INTO v_demo_after
  FROM `demo_movimientos` dm
  INNER JOIN `demos` d ON d.`id_demo` = dm.`id_demo`
  WHERE d.`id_vehiculo` = 1;

  IF v_estado_after <> v_estado_before OR v_hist_after <> v_hist_before OR v_demo_after <> v_demo_before THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: Discrepancia de conteos tras el rollback.';
  END IF;

  COMMIT;
END$$

DELIMITER ;

CALL `sp_tmp_rollback_catalogo_v1`();
DROP PROCEDURE IF EXISTS `sp_tmp_rollback_catalogo_v1`;

SELECT `id_comando`, `id_vehiculo`, `codigo`, `nombre`, `activo`
FROM `comandos`
WHERE `id_vehiculo` = 1
ORDER BY `id_comando` ASC;
