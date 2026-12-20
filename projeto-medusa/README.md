# Testando Força Bruta com Medusa e Kali Linux

Esse repositório é o meu projeto do desafio de Cybersecurity da DIO. A ideia era montar um laboratório simples pra entender na prática como funciona um ataque de força bruta, usando o Kali Linux e a ferramenta Medusa contra máquinas de teste (Metasploitable 2 e DVWA).

> Observação: fiz essa prática há um tempo, então esse README é uma reconstrução baseada no que eu lembro e no que estudei, com IPs e algumas saídas de exemplo (ilustrativas, não captura exata do teste). O objetivo aqui é documentar o entendimento do processo e das ferramentas, não apresentar um laudo com evidência forense do ataque.

Nada aqui foi feito contra sistema de verdade é tudo em VM isolada, na minha própria máquina, só pra estudo.

## O que eu montei

- 2 VMs no VirtualBox: Kali Linux (atacante) e Metasploitable 2 (alvo, que já vem com o DVWA instalado).
- Rede host-only, pra ficar tudo isolado e não ter risco de sair pra internet ou pra minha rede real.
- Testei 3 cenários: FTP, formulário de login do DVWA, e SMB.

Os IPs abaixo (`192.168.56.10` para o Kali e `192.168.56.20` para o Metasploitable) são apenas exemplos de uma faixa host-only típica no seu ambiente, use `ip a` em cada VM pra descobrir os IPs reais.

## 1. Primeiro, dando uma olhada no alvo (Nmap)

Antes de atacar qualquer coisa, rodei um scan pra ver quais portas/serviços estavam abertos:

```bash
nmap -sV -p- 192.168.56.20
```

O Metasploitable 2 normalmente expõe várias portas abertas por padrão, incluindo FTP (21), HTTP/DVWA (80) e SMB (139/445) foi nesses 3 serviços que concentrei os testes.

## 2. Força bruta no FTP

Usei o módulo de FTP do Medusa, passando uma lista de usuários e uma de senhas:

```bash
medusa -h 192.168.56.20 -U wordlists/usuarios.txt -P wordlists/senhas.txt -M ftp -t 4 -f
```

- `-U` e `-P` são os arquivos de usuário e senha
- `-M ftp` é o módulo do serviço
- `-f` para quando acha a primeira combinação que funciona

O Metasploitable 2 tem uma credencial padrão documentada (`msfadmin:msfadmin`), que normalmente é o tipo de combinação que esse ataque descobre nesse ambiente. Pra confirmar o acesso, basta logar de verdade com `ftp 192.168.56.20`.

## 3. Força bruta no formulário do DVWA

Aqui é um pouco mais chato porque o DVWA usa token CSRF e cookie de sessão, então não dá só pra apontar o Medusa direto. Usei o script `scripts/get_dvwa_token.sh` pra pegar esses valores antes de rodar o ataque:

```bash
./scripts/get_dvwa_token.sh 192.168.56.20
```

Depois rodei o ataque no módulo de brute force do próprio DVWA (deixando a segurança em "low" pra facilitar):

```bash
medusa -h 192.168.56.20 -U wordlists/usuarios.txt -P wordlists/senhas.txt \
  -M http -m DIR:/vulnerabilities/brute/ \
  -m FORM:"username=^USER^&password=^PASS^&Login=Login" -T 10
```

Também testei com Hydra, que achei um pouco mais fácil de configurar pra formulário web:

```bash
hydra -L wordlists/usuarios.txt -P wordlists/senhas.txt 192.168.56.20 http-get-form \
  "/vulnerabilities/brute/:username=^USER^&password=^PASS^&Login=Login:F=incorrect" \
  -c "security=low; PHPSESSID=<valor_capturado_no_script>"
```

O `PHPSESSID` muda a cada execução, então ele precisa ser pego na hora, pelo script, antes de rodar o ataque.

## 4. Password spraying no SMB

Esse é diferente do brute force normal: em vez de testar várias senhas pra um usuário só, eu testo **uma senha só** contra **vários usuários**. É uma técnica usada pra não travar conta por excesso de tentativa.

Primeiro enumerei os usuários do SMB:

```bash
enum4linux -U 192.168.56.20
```

E usei esses nomes na minha wordlist de usuários. Depois rodei o spray:

```bash
medusa -h 192.168.56.20 -U wordlists/usuarios.txt -p "msfadmin" -M smbnt -t 2
```

Repara que aqui é `-p` (senha única) e não `-P` (lista de senhas) — essa é a diferença pro brute force tradicional.

## Wordlists

Estão na pasta [`/wordlists`](./wordlists). São listas bem simples e genéricas, com usuários/senhas padrão e óbvios (tipo `admin`, `msfadmin`, `123456`) o tipo de combinação que normalmente já é suficiente pra "quebrar" o Metasploitable 2, que é feito de propósito com falhas básicas de segurança. Pra um teste mais sério dá pra usar a `rockyou.txt` que já vem no Kali.

## O que esse tipo de ataque normalmente encontra nesse ambiente

Como não guardei a saída exata dos meus testes, deixo aqui o que é documentado/esperado nesse tipo de ambiente de prática (Metasploitable 2 tem credenciais padrão conhecidas e documentadas publicamente):

| Serviço | Técnica | Credencial comumente encontrada |
|---|---|---|
| FTP | Brute force | msfadmin / msfadmin |
| DVWA (login web) | Brute force em formulário | admin / password |
| SMB | Password spraying | msfadmin / msfadmin |

## Como evitar isso (mitigação)

Pesquisando um pouco, algumas coisas simples que já ajudam bastante:

- Trocar senha padrão por senha forte (parece óbvio, mas foi exatamente isso que esse tipo de ataque explora).
- Bloquear a conta depois de algumas tentativas erradas (lockout).
- Colocar um limite de tentativas por tempo (rate limiting) ou algo tipo fail2ban.
- Usar CAPTCHA em formulário de login depois de X tentativas falhas.
- Ativar autenticação em duas etapas quando der.
- No SMB, não deixar enumeração anônima de usuário liberada.
- No FTP, preferir usar SFTP/FTPS em vez de FTP puro (que manda tudo sem criptografia).

## O que eu aprendi com isso

- Entendi na prática a diferença entre brute force "normal" (muitas senhas, um usuário) e password spraying (poucas senhas, muitos usuários) e por que o segundo é mais difícil de detectar.
- Vi que atacar um formulário web é mais trabalhoso que atacar um serviço de rede direto, porque tem token e cookie no meio.
- Entendi como a enumeração de usuário (SMB) ajuda muito antes de um spraying, porque você já sabe em quem "atirar".
- Ficou bem claro que coisas simples (senha forte + bloqueio de conta) já resolvem boa parte desses ataques básicos.

## Sobre o uso de IA

   Utilizei IA como apoio para organizar a estrutura do README, revisar comandos e sugerir texto de mitigação.

## Referências

- [Medusa](http://www.foofus.net/jmk/medusa/medusa.html)
- [Kali Linux](https://www.kali.org/)
- [DVWA](http://www.dvwa.co.uk/)
- [Nmap](https://nmap.org/book/)

---
Projeto feito como desafio de código da DIO
