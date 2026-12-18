# Escaleras y puertas para el modo guía

Ningún modelo público con licencia comercial detectaba bien escaleras y puertas.
Se probaron dos de Google (Apache 2.0) sobre fotos de Open Images donde la escalera
se ve grande:

| Modelo | Encuentra la escalera | Avisos falsos |
|---|---|---|
| SSD MobileNet v2 Open Images | 28 % | 4 % |
| DeepLab v3 ADE20K (segmentación) | 66 % | 23 % |

Por eso se entrenó una **cabeza pequeña** (≈1 M de parámetros) que se apoya en lo
que el modelo D-FINE-S Objects365 de la app ya calcula. Va dentro del mismo archivo
(`assets/modelos/dfine-s-obj365-guia-v1.onnx`):

- Las 365 clases de siempre dan **exactamente** lo mismo que antes (se comprueba en
  `7_verificar.py`).
- Agrega las clases 365 (`stairs`) y 366 (`door`) a las salidas.
- Cuesta ~2 % más de tiempo y 5 MB más que el modelo original. No es un segundo modelo.

## Resultado

Medido con la misma regla con que avisa la app (tamaño y posición, ver
`lib/logica/puertas_y_escaleras.dart`), umbral 0,7 elegido con las fotos de
validación de Open Images y medido en las de **prueba**, que el entrenamiento nunca vio:

| Clase | Avisa cuando debe | Avisa sin que haya (por foto) |
|---|---|---|
| Escalera | 65 % (91 fotos) | 7 % (154 fotos) |
| Puerta | 38 % (71 fotos) | 6 % (143 fotos) |

La app además exige verla en 2 de 3 fotos seguidas, lo que baja los avisos falsos
sueltos. **Falta medirlo con el teléfono en la calle**: las fotos de Open Images
no se parecen del todo a lo que ve un celular a la altura del pecho, y las escaleras
que **bajan** se ven poco en esas fotos. Es un apoyo, nunca reemplaza el bastón.

## Datos y licencias

- Anotaciones de [Open Images V6](https://storage.googleapis.com/openimages/web/index.html)
  (Google), licencia **CC BY 4.0**. Las fotos son de Flickr con licencia CC BY 2.0
  y solo se usan para entrenar; no se distribuyen (están en `.gitignore`).
- Solo se cuenta como error lo que una persona verificó en esa foto: muchas fotos
  con escaleras tienen puertas sin anotar.
- Modelo base: D-FINE-S Objects365 (Apache 2.0).

## Repetirlo (CPU, sin GPU; unas 6 horas en total)

```bash
pip install torch torchvision onnx onnxruntime pillow transformers
# 0. El modelo base, sin la cabeza:
python ../modelos/exportar_dfine.py ustc-community/dfine-small-obj365 base.onnx
# 1-2. Etiquetas y fotos (~10 000 de entrenamiento, ~760 de prueba)
curl -o dl/val.csv  https://storage.googleapis.com/openimages/v5/validation-annotations-bbox.csv
#    (ver el inicio de cada script para los demás CSV que usa)
python 1_descargar_prueba.py
python 2_descargar_entrenamiento.py
# 3. Características del modelo base en int8 (~15 GB en disco)
python 3_extraer.py
# 4. Entrenar la cabeza (8 vueltas, ~20 min cada una)
python 4_entrenar.py 8
# 5. Medir (elegir el umbral con 'val', informar 'test')
python 5_evaluar.py cab.pt
# 6-7. Unir al modelo y comprobarlo
python 6_exportar.py dfine-s-obj365-guia-v2.onnx cab.pt
python 7_verificar.py dfine-s-obj365-guia-v2.onnx
```

Si se cambia el modelo, súbanle la versión al nombre (el plugin lo guarda en caché
por nombre) y actualicen `lib/services/detector_onnx.dart` y los umbrales.

Para mejorar de verdad: sumar fotos propias tomadas con el celular (ver
`../entrenamiento/README.md`), sobre todo de escaleras bajando.
