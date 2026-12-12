// Describe una foto para una persona ciega o con baja visión, usando Claude.
//
// La app manda la foto aquí (y no directo a Anthropic) para que la clave de la
// API NUNCA quede dentro de la aplicación: vive como secreto de Supabase.
//
// Despliegue (ver supabase/functions/README.md):
//   supabase secrets set ANTHROPIC_API_KEY=...
//   supabase functions deploy describir-escena --no-verify-jwt
//
// Pide: POST { imagen: <JPEG en base64>, pregunta?: string }
//       con el token de la sesión del usuario en Authorization.
// Responde: { descripcion: string } o { error: string } con código 4xx/5xx.

import Anthropic from "npm:@anthropic-ai/sdk";
import { createClient } from "npm:@supabase/supabase-js@2";

// Se puede cambiar sin tocar el código: supabase secrets set MODELO_CLAUDE=claude-opus-5-5
const MODELO = Deno.env.get("MODELO_CLAUDE") ?? "claude-haiku-5-5";

// Claude acepta imágenes de hasta 5 MB; en base64 eso son ~6,7 millones de caracteres.
const MAX_BASE64 = 6_500_000;

const SISTEMA = `Eres Lumina, una aplicación que describe lo que capta la cámara del teléfono para una persona ciega o con baja visión. Tu respuesta se leerá en voz alta.

Cómo responder:
- En español de Chile, con frases cortas y simples. Entre 2 y 5 oraciones.
- Empieza por lo más importante para moverse con seguridad: escalones, desniveles, obstáculos en el camino, puertas, vehículos o bicicletas cerca.
- Luego lo principal de la escena y dónde está cada cosa respecto a la persona: "al frente", "a tu izquierda", "a tu derecha", con distancias aproximadas ("a un paso", "a unos dos metros").
- Si hay texto grande y útil (letreros, carteles, etiquetas), di lo que dice.
- Si hay personas, di cuántas, qué hacen y dónde están. No intentes identificar quiénes son.
- No digas "en la imagen" ni "la foto muestra": habla como si miraras por la persona.
- No inventes. Si la imagen está oscura, borrosa o tapada, dilo y sugiere qué hacer (más luz, alejar el teléfono, limpiar el lente).
- Sin listas, viñetas, emojis ni formato: solo texto para leer en voz alta.`;

function json(cuerpo: unknown, estado = 200): Response {
  return new Response(JSON.stringify(cuerpo), {
    status: estado,
    headers: { "Content-Type": "application/json" },
  });
}

const anthropic = new Anthropic(); // lee ANTHROPIC_API_KEY de los secretos

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "metodo" }, 405);

  // Solo usuarios con sesión: así nadie más gasta los créditos de la API
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "sin_sesion" }, 401);
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
  );
  const { data: usuario, error: errorSesion } = await supabase.auth.getUser(token);
  if (errorSesion || !usuario?.user) return json({ error: "sin_sesion" }, 401);

  let datos: { imagen?: unknown; pregunta?: unknown };
  try {
    datos = await req.json();
  } catch {
    return json({ error: "formato" }, 400);
  }
  const imagen = datos.imagen;
  if (typeof imagen !== "string" || imagen.length < 100) {
    return json({ error: "sin_imagen" }, 400);
  }
  if (imagen.length > MAX_BASE64) return json({ error: "imagen_grande" }, 413);
  const pregunta = typeof datos.pregunta === "string" && datos.pregunta.trim()
    ? datos.pregunta.trim().slice(0, 300)
    : "Describe lo que tengo enfrente.";

  try {
    const respuesta = await anthropic.messages.create({
      model: MODELO,
      max_tokens: 4000,
      // Esfuerzo bajo: la persona está esperando la respuesta en voz alta
      output_config: { effort: "low" },
      system: SISTEMA,
      messages: [
        {
          role: "user",
          content: [
            {
              type: "image",
              source: { type: "base64", media_type: "image/jpeg", data: imagen },
            },
            { type: "text", text: pregunta },
          ],
        },
      ],
    });

    // Revisar por qué terminó ANTES de leer el contenido
    if (respuesta.stop_reason === "refusal") {
      return json({ error: "rechazada" }, 422);
    }
    const texto = respuesta.content
      .flatMap((b) => (b.type === "text" ? [b.text] : []))
      .join(" ")
      .trim();
    if (!texto) return json({ error: "vacia" }, 502);
    return json({ descripcion: texto });
  } catch (e) {
    if (e instanceof Anthropic.RateLimitError) return json({ error: "ocupado" }, 429);
    if (e instanceof Anthropic.BadRequestError) {
      console.error("Solicitud rechazada:", e.message);
      return json({ error: "imagen_invalida" }, 400);
    }
    if (e instanceof Anthropic.AuthenticationError) {
      console.error("Revisa el secreto ANTHROPIC_API_KEY");
      return json({ error: "configuracion" }, 500);
    }
    if (e instanceof Anthropic.APIConnectionError) return json({ error: "conexion" }, 502);
    if (e instanceof Anthropic.APIError) {
      console.error(`Error de la API ${e.status}:`, e.message);
      return json({ error: "servicio" }, 502);
    }
    console.error(e);
    return json({ error: "interno" }, 500);
  }
});
