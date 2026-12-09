"""
Utilidades de Seguridad y Criptografía para Autenticación IoT
Actividad 4.3 · Plataforma de Control Remoto IoT Excavadora CAT-320
"""

import hashlib
import secrets
from typing import Optional


def hash_password(password: str) -> str:
    """Genera un hash seguro para la contraseña usando PBKDF2-HMAC-SHA256 con sal aleatoria."""
    if not password:
        return ""
    salt = secrets.token_hex(16)
    iterations = 100000
    key = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), iterations)
    return f"pbkdf2_sha256${iterations}${salt}${key.hex()}"


def verify_password(plain_password: str, hashed: Optional[str]) -> bool:
    """Verifica si la contraseña en texto plano coincide con el hash almacenado."""
    if not plain_password or not hashed:
        return False
    try:
        parts = hashed.split("$")
        if len(parts) == 4 and parts[0] == "pbkdf2_sha256":
            iterations = int(parts[1])
            salt = parts[2]
            stored_key = parts[3]
            key = hashlib.pbkdf2_hmac("sha256", plain_password.encode("utf-8"), salt.encode("utf-8"), iterations)
            return secrets.compare_digest(key.hex(), stored_key)
        
        # Compatibilidad con hash SHA-256 directo
        if len(hashed) == 64 and all(c in "0123456789abcdefABCDEF" for c in hashed):
            computed = hashlib.sha256(plain_password.encode("utf-8")).hexdigest()
            return secrets.compare_digest(computed.lower(), hashed.lower())
        
        # Comparación directa si está en texto plano inicial
        return secrets.compare_digest(plain_password, hashed)
    except Exception:
        return False


def generate_session_token() -> str:
    """Genera un token de sesión criptográficamente seguro."""
    return secrets.token_urlsafe(32)
