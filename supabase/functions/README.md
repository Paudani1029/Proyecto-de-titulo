# Funciones de Supabase

## describir-escena

Describe con IA (Claude, de Anthropic) lo que capta la cámara. La usa el comando
de voz "descríbeme con detalle".

La app **no** llama a Anthropic directamente: manda la foto a esta función, que
tiene la clave guardada como secreto. Así la clave nunca queda dentro de la app
(cualquiera podría sacarla del APK).

### Desplegar

1. Instala la CLI de Supabase y entra a tu proyecto:
   ```bash
   supabase login
   supabase link --project-ref evmfhovwvwptrowmdzqw
   ```
2. Crea una clave de API en https://platform.claude.com (Settings → API keys) y
   guárdala como secreto (no la pegues en ningún archivo del proyecto):
   ```bash
   supabase secrets set ANTHROPIC_API_KEY=tu-clave
   ```
3. Despliega:
   ```bash
   supabase functions deploy describir-escena --no-verify-jwt
   ```
   `--no-verify-jwt` es porque la función revisa la sesión por su cuenta
   (funciona con las claves nuevas `sb_publishable_...`). Igual rechaza a quien
   no haya iniciado sesión, para que nadie más gaste tus créditos.

### Modelo

Por defecto usa `claude-haiku-5-5`: es rápido y barato (~0,1 USD por cada
millón de tokens de entrada; una foto son unos 1.600 tokens), y aquí la rapidez
importa porque la persona espera la respuesta en voz alta. Para descripciones
más finas, a cambio de más demora y costo:
```bash
supabase secrets set MODELO_CLAUDE=claude-opus-5-5
```

### Privacidad

La foto pasa por Supabase y Anthropic para analizarse. Por eso la función está
**desactivada por defecto** en la app (Ajustes → "Descripción con IA").
