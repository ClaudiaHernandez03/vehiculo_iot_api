-- ============================================================================
-- ARCHIVO: 07_actualizar_permisos_invitado_v2.sql
-- PROPÓSITO: Actualización separada y segura del texto descriptivo de permisos
--            del usuario #103 (rol INVITADO) tras confirmar catálogo v2.
--
-- SEGURIDAD:
--   - Verifica que el catálogo del vehículo #1 ya esté en v2.
--   - Verifica que el usuario #103 exista y tenga rol 'INVITADO'.
--   - Solo actualiza si conserva la cadena semilla v1 exacta; si fue
--     personalizado, lo conserva intacto e informa el resultado.
-- ============================================================================

USE `vehiculo_iot`;

DROP PROCEDURE IF EXISTS `sp_tmp_actualizar_permisos_invitado_v2`;

DELIMITER $$

CREATE PROCEDURE `sp_tmp_actualizar_permisos_invitado_v2`()
BEGIN
  DECLARE v_db VARCHAR(64);
  DECLARE v_v2_valid_count INT DEFAULT 0;
  DECLARE v_user_exists INT DEFAULT 0;
  DECLARE v_rol VARCHAR(30) DEFAULT NULL;
  DECLARE v_permisos VARCHAR(255) DEFAULT NULL;
  DECLARE v_seed_v1 VARCHAR(255) DEFAULT 'Catálogo Público y Prueba Temporal Exclusiva 60s (Orugas #9,#11,#2,#4 + Luz #8)';
  DECLARE v_seed_v2 VARCHAR(255) DEFAULT 'Catálogo Público y Prueba Temporal Exclusiva 60s (Orugas #1,#2,#3,#4 + Luz #10)';

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SELECT DATABASE() INTO v_db;
  IF v_db IS NULL OR v_db <> 'vehiculo_iot' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: La base de datos activa debe ser vehiculo_iot.';
  END IF;

  START TRANSACTION;

  -- 1. Comprobar que el catálogo del vehículo 1 ya está en v2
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
      SET MESSAGE_TEXT = 'ERROR: El catálogo del vehículo 1 aún no está en versión v2. Ejecute primero 05_migracion_catalogo_ids_v2.sql.';
  END IF;

  -- 2. Comprobar que el usuario 103 existe y es INVITADO
  SELECT COUNT(*), MAX(`rol`), MAX(`permisos`)
  INTO v_user_exists, v_rol, v_permisos
  FROM `usuarios_iot`
  WHERE `id_usuario` = 103
  FOR UPDATE;

  IF v_user_exists <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: No existe el usuario id_usuario = 103 en usuarios_iot.';
  END IF;

  IF v_rol <> 'INVITADO' THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'ERROR: El usuario 103 no tiene rol INVITADO.';
  END IF;

  -- 3. Actualizar únicamente si coincide exactamente con el texto semilla v1
  IF v_permisos = v_seed_v1 THEN
    UPDATE `usuarios_iot`
    SET `permisos` = v_seed_v2
    WHERE `id_usuario` = 103
      AND `rol` = 'INVITADO'
      AND `permisos` = v_seed_v1;

    COMMIT;
    SELECT 'ACTUALIZADO' AS `estado`, 'Permisos del usuario 103 (INVITADO) actualizados a v2.' AS `detalle`, v_seed_v2 AS `permisos_actuales`;
  ELSE
    COMMIT;
    SELECT 'CONSERVADO' AS `estado`, 'Permisos del usuario 103 conservados sin cambios (no coincidían con semilla v1).' AS `detalle`, v_permisos AS `permisos_actuales`;
  END IF;
END$$

DELIMITER ;

CALL `sp_tmp_actualizar_permisos_invitado_v2`();
DROP PROCEDURE IF EXISTS `sp_tmp_actualizar_permisos_invitado_v2`;
