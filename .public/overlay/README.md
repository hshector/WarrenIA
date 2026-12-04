# WarrenIA

Mi asistente personal de inversión: te dice qué comprar cada mes y por qué, vigila la cartera y calcula cuánto IRPF pagarías antes de vender. Todo con datos verificables y cálculos que se pueden reproducir.

<p>
  <img src="docs/screenshots/mobile-inicio.png" width="250" alt="Inicio">
  <img src="docs/screenshots/mobile-radar.png" width="250" alt="Momentum Radar">
  <img src="docs/screenshots/mobile-cartera.png" width="250" alt="Cartera">
</p>

<sub>Capturas con datos de demostración.</sub>

## Qué hace

- **Plan:** qué comprar este mes (ETF global, diversificadores, momentum y liquidez opcional), con fiscalidad española y proyección de patrimonio.
- **Momentum Radar:** un screener cuantitativo explicable. Cada puesto dice de qué sale.
- **Cartera:** FIFO, rentabilidad TWR y TIR, y desviación frente a tus objetivos. Importa el CSV de Trade Republic tal cual.
- **Antes de vender:** el IRPF estimado de una venta antes de hacerla, con lotes FIFO, tramos del ahorro y la regla de recompra.
- **Alertas:** avisos push cuando cambia una señal.

> Es una herramienta de análisis. **No ejecuta operaciones**, no se conecta a ningún bróker y no vende predicciones como certezas.

## Cómo está hecho

| | |
|---|---|
| Motor de datos y momentum | `engine/`: Python, se ejecuta cada noche en GitHub Actions |
| Web | `web/`: Next.js + TypeScript + Tailwind, instalable como PWA, en Vercel |
| Datos | Supabase: Postgres con RLS, login por enlace mágico y almacenamiento privado |
| Metodología | `config/*.yaml`, versionada: cada ranking guarda el hash de su configuración |

Lo que más trabajo llevó:

- **Sin mirar al futuro.** El mismo código calcula el ranking de hoy, el histórico y el backtest, y solo lee datos anteriores a cada fecha. Hay un test que «envenena» el futuro y comprueba que las señales no cambian.
- **Precios ajustados por el propio motor**, a partir de barras sin ajustar, splits y dividendos.
- **Pesos fijados a priori**, no buscando el mejor backtest. Su robustez se mide en cada ejecución.
- **Coste: 0 € al mes**, con las limitaciones documentadas.

Documentación: [metodología](docs/METHODOLOGY.md) · [validación](docs/BACKTEST.md) · [fuentes de datos](docs/DATA_SOURCES.md) · [arquitectura](docs/ARCHITECTURE.md) · [auditoría](docs/AUDITORIA.md) · [puesta en marcha](docs/DEPLOY.md).

## Probarlo en local, con datos de demostración

```bash
python -m venv .venv && . .venv/bin/activate && pip install -e "./engine[dev]"
python -m warrenia_engine demo && python -m warrenia_engine backtest   # mercado sintético, marcado como DEMO
cd web && npm ci && WARRENIA_LOCAL_MODE=1 npm run dev                   # http://localhost:3000
```

Tests: `cd engine && pytest -q` · `cd web && npm test` · `cd web && npm run build && npx playwright test`.

---

Este repo es un espejo: se publica cada cierto tiempo desde el repo de trabajo. Casi todo el código lo escribe Claude Code. Nada de esto es asesoramiento financiero.
