# Monitoramento de Memória do TSplus HTML5 no Zabbix 5.0

Monitoramento do consumo de memória do **servidor HTML5 (Java)** do **TSplus** através do **Zabbix Agent (Windows)**, com coleta via script PowerShell e alerta automático quando a **memória livre cai abaixo de 10%** do total.

---

## 📑 Índice

1. [Visão geral](#-visão-geral)
2. [Como funciona (arquitetura)](#-como-funciona-arquitetura)
3. [Arquivos do projeto](#-arquivos-do-projeto)
4. [Pré-requisitos](#-pré-requisitos)
5. [Instalação passo a passo](#-instalação-passo-a-passo)
6. [Validação e testes](#-validação-e-testes)
7. [Itens, triggers e gráficos](#-itens-triggers-e-gráficos)
8. [Troubleshooting](#-troubleshooting)
9. [Manutenção e observações](#-manutenção-e-observações)
10. [Referência rápida](#-referência-rápida)

---

## 🎯 Visão geral

A página de diagnóstico HTML5 do TSplus (acessível apenas via `localhost` no próprio servidor TS) expõe os seguintes valores de memória da JVM:

```
AllocatedMemory: 27mb
PresumableFreeMemory: 15332mb
TotalMemory: 15359mb
```

Este projeto captura esses valores automaticamente e os envia ao Zabbix, permitindo:

- 📊 Acompanhar o consumo de memória ao longo do tempo (histórico + gráfico).
- 🚨 Alertar quando a **memória livre fica abaixo de 10%** do total.
- ⚠️ Alertar quando a **coleta falha** (URL inacessível, serviço HTML5 parado, etc.).

---

## 🧭 Como funciona (arquitetura)

```
┌─────────────────────────────────────────────┐        ┌──────────────────────┐
│         SERVIDOR TSPLUS (Windows)            │        │    ZABBIX SERVER 5.0  │
│                                              │        │                       │
│  ┌────────────────┐   http://localhost/xxxx  │        │   Passive check       │
│  │ Serviço HTML5  │◄─────────────────┐       │        │   porta 10050         │
│  │  (Java/TSplus) │                  │       │        │                       │
│  └────────────────┘                  │       │        │   ┌───────────────┐   │
│                          ┌───────────┴─────┐ │  10050 │   │ Item          │   │
│  ┌────────────────┐      │ Get-TSplusMem   │ │◄───────┼───┤ tsplus.mem[*] │   │
│  │ Zabbix Agent   │─────►│    .ps1         │ │        │   └───────────────┘   │
│  │ (UserParameter)│      └─────────────────┘ │        │          │            │
│  └────────────────┘                          │        │          ▼            │
│                                              │        │   ┌───────────────┐   │
└─────────────────────────────────────────────┘        │   │ Trigger < 10% │   │
                                                        │   └───────────────┘   │
                                                        └──────────────────────┘
```

**Fluxo:** o Zabbix Server solicita a chave `tsplus.mem[<métrica>]` → o Zabbix Agent (no servidor TS) executa o `Get-TSplusMem.ps1` → o script lê a URL de diagnóstico, extrai o valor e devolve um número → o Zabbix armazena e avalia o trigger.

> **Importante:** o Zabbix Agent **precisa** estar instalado no **próprio servidor TSplus**, pois a URL de diagnóstico só responde via `localhost`.

---

## 📂 Arquivos do projeto

| Arquivo | Função | Destino sugerido |
|---------|--------|------------------|
| `Get-TSplusMem.ps1` | Script coletor (PowerShell) | `C:\Zabbix\Scripts\` |
| `userparameter_tsplus.conf` | Define a chave `tsplus.mem[*]` no agent | pasta de Include do agent |
| `template_tsplus_html5_memory_zabbix50.xml` | Template do Zabbix (itens + triggers + gráfico) | importar no frontend |

---

## ✅ Pré-requisitos

- **Servidor TSplus** com Windows 64 bits e o **serviço HTML5** ativo.
- **Zabbix Agent (Windows)** instalado **no servidor TSplus**.
- **Zabbix Server 5.0** com acesso de rede ao servidor TS na porta **10050 (TCP)**.
- Permissão de execução de PowerShell (o UserParameter já usa `-ExecutionPolicy Bypass`).
- URL de diagnóstico HTML5 conhecida (ex.: `http://localhost/w0j41`).

> ⚠️ **Atenção ao path da URL:** em algumas versões do TSplus o path (`w0j41`) pode mudar quando o serviço HTML5 é reiniciado. Confirme a URL após um restart do serviço antes de colocar em produção. Se ela mudar, ajuste o parâmetro `-Url` no script/UserParameter.

---

## 🚀 Instalação passo a passo

### Passo 1 — Copiar o script

1. Crie a pasta `C:\Zabbix\Scripts\`.
2. Copie o arquivo **`Get-TSplusMem.ps1`** para dentro dela.

### Passo 2 — Registrar o UserParameter

O conteúdo do `userparameter_tsplus.conf` é:

```ini
UserParameter=tsplus.mem[*],powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Zabbix\Scripts\Get-TSplusMem.ps1" -Metric "$1"
```

1. Localize a diretiva **`Include`** no seu `zabbix_agentd.conf`. No ambiente atual ela aponta para:
   ```ini
   Include=C:\Program Files\Zabbix Agent\zabbix_agentd.d\
   ```
2. Copie o **`userparameter_tsplus.conf`** para **exatamente essa pasta**:
   ```
   C:\Program Files\Zabbix Agent\zabbix_agentd.d\userparameter_tsplus.conf
   ```
   > Como o Include aponta para uma **pasta** (sem `*.conf`), todos os arquivos dentro dela são carregados. Só garanta que o arquivo esteja no diretório certo.

### Passo 3 — Ajustar o Timeout (essencial!)

Cada coleta abre um processo PowerShell novo (cold start) + faz uma requisição HTTP, o que costuma estourar o Timeout padrão de **3 segundos**. No `zabbix_agentd.conf`, defina:

```ini
Timeout=30
```

### Passo 4 — Reiniciar o agent

```powershell
Restart-Service "Zabbix Agent"
```

### Passo 5 — Importar o template

1. No frontend do Zabbix: **Configuration → Templates → Import**.
2. Selecione **`template_tsplus_html5_memory_zabbix50.xml`** e confirme.

### Passo 6 — Vincular o template ao host

1. Em **Configuration → Hosts**, abra o host do servidor TS.
   - O **Host name** deve ser **idêntico** ao `Hostname` do agent (ex.: `martucci.srv-tsplus-sec`).
2. Aba **Templates** → adicione **`Template App TSplus HTML5 Memory`** → **Update**.

---

## 🧪 Validação e testes

### Teste 1 — Script isolado (no servidor TS)

```powershell
cd C:\Zabbix\Scripts
powershell -NoProfile -ExecutionPolicy Bypass -File .\Get-TSplusMem.ps1 -Metric total
powershell -NoProfile -ExecutionPolicy Bypass -File .\Get-TSplusMem.ps1 -Metric free
powershell -NoProfile -ExecutionPolicy Bypass -File .\Get-TSplusMem.ps1 -Metric percentfree
```

Esperado: números como `15359`, `15332`, `99.83` (o percentual **com ponto**).
Se a URL for diferente, use `-Url "http://localhost/SEU_PATH"`.

### Teste 2 — Através do binário do agent (valida o UserParameter)

```powershell
& "C:\Program Files\Zabbix Agent\zabbix_agentd.exe" -c "C:\Program Files\Zabbix Agent\zabbix_agentd.conf" -t "tsplus.mem[percentfree]"
```

| Retorno | Significado |
|---------|-------------|
| `tsplus.mem[percentfree] [t\|99.83]` | ✅ Funcionando |
| `[t\|-1]` | Script rodou, mas não acessou/parseou a URL |
| `ZBX_NOTSUPPORTED` | Agent não carregou o `.conf` (pasta errada) ou não foi reiniciado |

### Teste 3 — A partir do Zabbix Server

```bash
zabbix_get -s IP_DO_SERVIDOR_TS -k "tsplus.mem[percentfree]"
```

Se retornar o número, a comunicação passiva (porta 10050) está OK.

---

## 📊 Itens, triggers e gráficos

### Itens

| Item | Chave | Tipo | Unidade |
|------|-------|------|---------|
| Memória Total | `tsplus.mem[total]` | Unsigned | MB |
| Memória Livre | `tsplus.mem[free]` | Unsigned | MB |
| Memória Alocada | `tsplus.mem[allocated]` | Unsigned | MB |
| % Memória Livre | `tsplus.mem[percentfree]` | Float | % |

Intervalo de coleta padrão: **1 minuto**.

### Triggers

**1. Memória livre abaixo de 10% (severidade High):**
```
{HOST:tsplus.mem[percentfree].last()}<10 and {HOST:tsplus.mem[percentfree].last()}>=0
```
O `>=0` evita alarme falso quando o script retorna `-1` (falha de coleta).

**2. Falha na coleta (severidade Warning):**
```
{HOST:tsplus.mem[percentfree].last()}=-1 or {HOST:tsplus.mem[percentfree].nodata(5m)}=1
```

### Gráfico

**TSplus HTML5 - Uso de Memória** — sobrepõe Total, Livre e Alocada.

---

## 🛠️ Troubleshooting

### 1. O item `percentfree` fica sem dados (mas os outros funcionam)

**Causa:** locale **pt-BR** faz o PowerShell usar **vírgula** decimal (`99,83`); o Zabbix rejeita vírgula em itens Float.
**Solução:** já corrigida no script — a saída do `percentfree` usa `InvariantCulture` (ponto). Garanta que está usando a **versão atualizada** do `Get-TSplusMem.ps1`. Depois, no item, use **Execute now / Check now** para forçar nova coleta.

### 2. `ZBX_NOTSUPPORTED` ao consultar `tsplus.mem[...]`

- O `userparameter_tsplus.conf` **não** está na pasta apontada pelo `Include`.
- O serviço **Zabbix Agent** não foi reiniciado após adicionar o arquivo.
- Sintaxe do UserParameter incorreta.
✅ Confira a pasta (`...\zabbix_agentd.d\`), reinicie o agent e refaça o Teste 2.

### 3. Retorna sempre `-1`

O script roda, mas não conseguiu ler a página. Verifique:

- **URL / path mudou?** Reinicie o serviço HTML5 e confirme a URL atual; ajuste o `-Url`.
- **Serviço HTML5 do TSplus parado?** Acesse a URL manualmente pelo navegador do servidor.
- **Formato da página mudou?** Rode `.\Get-TSplusMem.ps1 -Metric raw` para ver o conteúdo bruto e conferir se as strings `TotalMemory`, `PresumableFreeMemory` e `AllocatedMemory` ainda existem.

### 4. Timeout / valor intermitente

**Causa:** overhead do PowerShell estourando o Timeout do agent.
**Solução:** confirme `Timeout=30` no `zabbix_agentd.conf` e reinicie o agent.

### 5. `zabbix_get` dá timeout a partir do server

- Porta **10050 TCP** bloqueada no firewall do Windows (libere para o IP do Zabbix Server).
- Diretiva `Server=` do agent não inclui o IP do Zabbix Server.
- Serviço do agent parado.

### 6. Host não recebe dados mesmo com tudo OK

- O **Host name** no frontend deve ser **idêntico** ao `Hostname` do agent (case sensitive).
- O template está vinculado ao host correto?

### 7. Memória livre aparece como "15.33 KMB" (rótulo estranho)

**Causa:** cosmético. O Zabbix aplica o prefixo **K** a valores acima de 1000 e concatena com a unidade `MB` → `KMB`. O valor está correto.
**Solução (opcional):** trocar a unidade dos itens de memória (de `MB` para vazio, ou armazenar em bytes com unidade `B` para o Zabbix exibir `GB` automaticamente).

### 8. Item marcado como "Not supported" no frontend

Após corrigir a causa raiz, abra o item e clique em **Execute now** (ou salve sem alterações) para limpar o estado de erro e reativar a coleta.

---

## 🔧 Manutenção e observações

- **Métricas disponíveis** no script: `free`, `total`, `allocated`, `percentfree` e `raw` (debug).
- **Alterar a URL:** edite o parâmetro `-Url` no `userparameter_tsplus.conf` (recomendado) ou o valor padrão dentro do script.
- **Alterar o limite do alerta:** edite o trigger no template/host (troque `<10` pelo percentual desejado).
- **Intervalo de coleta:** ajustável nos itens (`Update interval`); 1 minuto é o padrão.
- **Segurança:** o script apenas lê uma página HTTP local e devolve números; não altera nada no servidor.

---

## ⚡ Referência rápida

```powershell
# Testar o script diretamente
.\Get-TSplusMem.ps1 -Metric percentfree -Url "http://localhost/w0j41"

# Testar via agent
& "C:\Program Files\Zabbix Agent\zabbix_agentd.exe" -c "C:\Program Files\Zabbix Agent\zabbix_agentd.conf" -t "tsplus.mem[percentfree]"

# Reiniciar o agent
Restart-Service "Zabbix Agent"

# Testar do Zabbix Server
zabbix_get -s IP_DO_SERVIDOR_TS -k "tsplus.mem[percentfree]"
```

| Chave Zabbix | Retorno |
|--------------|---------|
| `tsplus.mem[total]` | Memória total (MB) |
| `tsplus.mem[free]` | Memória livre (MB) |
| `tsplus.mem[allocated]` | Memória alocada (MB) |
| `tsplus.mem[percentfree]` | % de memória livre (ponto decimal) |

---

*Documentação para monitoramento TSplus HTML5 no Zabbix 5.0 — System Way.*
