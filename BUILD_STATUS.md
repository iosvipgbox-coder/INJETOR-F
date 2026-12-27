# Status do projeto — 6.0.4 (build 33)

Versão configurada do app GBOX IOS VIP: **6.0.4 (build 33)**.

As consultas de política `/ipa_lock` e `/check_msg` continuam enviando `app_id=gbox`. O cliente Black Mods mantém seu cadastro/build próprios; este pacote não o contém nem o altera.

## Alterações desta atualização

- O fundo compartilhado usa a arte enviada para o tema de Ano Novo, no catálogo `NewYear2027Background`; a imagem original em WebP foi convertida para JPEG mantendo 736 × 1318 pixels.
- A paleta natalina vermelha foi substituída por verde-esmeralda e dourado, em sintonia com a identidade GBOX da imagem.
- Ao entrar no app após a tela da calculadora, aparece a saudação “Feliz Ano Novo!” e “Feliz 2027” por cerca de 2,3 segundos. Os brilhos decorativos são estáticos; não foram adicionadas partículas ou animações contínuas.
- O cartão da tela de Configurações e os acentos da tela de tutoriais acompanham a nova paleta.
- Cartões de patches mantêm a distinção de estados: ativo/disponível em verde, pendente/processando em dourado.
- A aba Tutoriais continua carregando a lista publicada no servidor, exibindo prévias e oferecendo reprodução embutida ou abertura no YouTube.
- Abas, favoritos e pastas recentes do gerenciador de arquivos continuam persistidos localmente.

## Versão e pipeline

- `Info.plist`, configurações Debug/Release do Xcode, rótulo no app e CodeMagic apontam para **6.0.4 (33)**.
- O workflow `filza-unsigned-ipa` fica disponível para início manual no Codemagic e não dispara automaticamente em pushes.
- O manifesto de distribuição `gbox-ipa-lock-5.0.17-build27.json` permanece desativado; sua versão e URL só devem mudar após publicar uma IPA assinada e confirmar o endereço direto.

## Verificação e distribuição

As auditorias `python3 tools/validate_patch_security.py`, `python3 tools/validate_ipa_resources.py --source-only` e os testes locais de regressão devem passar. A compilação e assinatura da IPA precisam ser feitas no Codemagic ou em macOS com Xcode; este ambiente não contém `xcodebuild` nem `swift`.
