# Voces de la ronda 13. Se generan en esta PC con Chatterbox Multilingual (Resemble AI, codigo y pesos MIT) a partir de voces
# donadas con licencia CC0 (Kyutai "voice-donations" y "voice-zero"). Aqui esta el guion: hablante, referencia por idioma,
# emocion (exaggeration), ritmo (cfg) y retoque con ffmpeg. generar.py lo lee.
# (id, hablante, ingles, espanol[, emocion])
CAST = {
    # hablante: referencia en ingles, en espanol, emocion, cfg, tono en semitonos (en, es), velocidad, filtro final
    'Frank':   dict(en='oldNerd', es='Enrique_(Spanish)', ex=0.75, cfg=0.32, st=(-1.0, -1.5), sp=1.0),
    'Kim':     dict(en='Hannah', es='spanish-limaperu', ex=0.85, cfg=0.3, st=(0, 0), sp=1.03),
    'Rico':    dict(en='Fred_Mara', es='Alejandro_espanol_latino', ex=1.05, cfg=0.28, st=(2.5, 1.5), sp=1.05),
    'Dolores': dict(en='caro_davy', es='Andrea_(Spanish)', ex=0.95, cfg=0.3, st=(0, -1.6), sp=.97),
    # Copycats: al pedir un favor la voz les cambia. Suena cercana, un poco hueca: es una pista.
    'CopyM':   dict(en='peter_yearsley', es='Victor_Garcia', ex=0.62, cfg=0.42, st=(-1.5, -1.5), sp=.93, fx='hollow'),
    'CopyF':   dict(en='Lara', es='Andrea_(Spanish)', ex=0.62, cfg=0.42, st=(-1.0, .5), sp=.93, fx='hollow'),
    # Los tres, en la cinematica inicial
    'Tomas':   dict(en='Butter', es='Sr_Erick', ex=0.7, cfg=0.45, st=(-5.0, -5.0), sp=.88, fx='deep'),
    'Carla':   dict(en='Hannah', es='spanish-limaperu', ex=0.75, cfg=0.42, st=(-1.5, -1.5), sp=.88, fx='whisper'),
    'Pete':    dict(en='Fred_Mara', es='Gonzalo', ex=1.05, cfg=0.35, st=(4.0, 3.5), sp=.92, fx='whisper'),
}
LINES = [
    ('END_1', 'Frank', "Five in the morning. The rain finally stopped.", "Las cinco de la mañana. Por fin dejó de llover."),
    ('END_2', 'Frank', "I'm Frank, the mailman. Thirty years on this street. I knew all three of them.", "Soy Frank, el cartero. Treinta años en esta calle. Yo conocí a los tres."),
    ('END_3', 'Frank', "Tomas, Pete and Carla. One cold night, they knocked on every door.", "Tomás, Pete y Carla. Una noche de frío tocaron todas las puertas."),
    ('END_4', 'Frank', "Nobody opened. I was home. I heard them too.", "Nadie abrió. Yo estaba en casa. También los oí.", .95),
    ('END_5', 'Frank', "That's why Alice keeps a light on. So somebody always answers.", "Por eso Alice deja una luz prendida. Para que siempre haya alguien que conteste."),
    ('END_6', 'Frank', "And tonight, that was you. Go home. Get some sleep.", "Y esta noche fuiste tú. Vete a casa. Duerme un poco."),
    ('W_1', 'Tomas', "We used to live on this street.", "Nosotros vivíamos en esta calle."),
    ('W_2', 'Carla', "One cold night, we knocked. Nobody answered.", "Una noche de frío tocamos la puerta. Nadie contestó."),
    ('W_3', 'Pete', "Now, we want to come in.", "Ahora, queremos entrar."),
    ('Y_1', 'CopyF', "Tell your friend, don't move. She only hears.", "Dile a tu amigo que no se mueva. Ella solo oye."),
    # Vecinos nuevos (los textos salen de CustomerService; aqui iguales)
    ('N_MrFrank_1', 'Frank', "Frank here. I carried mail for thirty years. My feet remember.", "Soy Frank. Repartí cartas treinta años. Mis pies todavía se acuerdan."),
    ('N_MrFrank_2', 'Frank', "Evening! Frank. No letters tonight, just me.", "¡Buenas! Soy Frank. Hoy no traigo cartas, solo vengo yo."),
    ('N_MrFrank_3', 'Frank', "It's Frank. I still walk my old route. Habit.", "Soy Frank. Sigo caminando mi vieja ruta. Costumbre."),
    ('N_MrFrank_T', 'Frank', "Much obliged. I'll deliver myself home now.", "Muy agradecido. Ahora me entrego yo solo en casa."),
    ('N_MrFrank_H', 'Frank', "Hey! It's Frank! Return to sender?!", "¡Oye! ¡Soy Frank! ¿Me devuelves al remitente?", 1.1),
    ('N_NurseKim_1', 'Kim', "Hi, it's Kim. Long shift at the clinic. Please be quick.", "Hola, soy Kim. Turno largo en la clínica. Rápido, por favor."),
    ('N_NurseKim_2', 'Kim', "Kim here. I haven't sat down since lunch. Yesterday's lunch.", "Soy Kim. No me siento desde el almuerzo. El de ayer."),
    ('N_NurseKim_3', 'Kim', "Evening! Nurse Kim. You look pale. Or is that the light?", "¡Buenas! La enfermera Kim. Te ves pálido. ¿O es la luz?"),
    ('N_NurseKim_T', 'Kim', "You're a lifesaver. And I would know.", "Me salvaste la vida. Y de eso sé."),
    ('N_NurseKim_H', 'Kim', "Excuse me? It's Kim! I just want to go to bed!", "¿Perdón? ¡Soy Kim! ¡Solo quiero irme a dormir!", 1.15),
    ('N_Rico_1', 'Rico', "Yo, Rico here! I skated all the way. Fell twice.", "¡Ey, soy Rico! Vine en patineta. Me caí dos veces."),
    ('N_Rico_2', 'Rico', "What's up? It's Rico. My board squeaks more than I do.", "¿Qué onda? Soy Rico. Mi patineta rechina más que yo."),
    ('N_Rico_3', 'Rico', "Rico at the window! Nice pajamas. Oh, that's your uniform.", "¡Rico en la ventanilla! Linda pijama. Ah, es tu uniforme."),
    ('N_Rico_T', 'Rico', "Sweet, thanks! Catch you later!", "¡Buenísimo, gracias! ¡Nos vemos!"),
    ('N_Rico_H', 'Rico', "Bro! It's Rico! Why are you shutting me out?", "¡Hermano! ¡Soy Rico! ¿Por qué me cierras?", 1.25),
    ('N_MrsDolores_1', 'Dolores', "Dolores here, honey. I brought no cookies. I ate them.", "Soy Dolores, mi vida. No traje galletas. Me las comí."),
    ('N_MrsDolores_2', 'Dolores', "Good evening. It's Dolores. My bird never stops talking.", "Buenas noches. Soy Dolores. Mi pájaro no se calla nunca."),
    ('N_MrsDolores_3', 'Dolores', "It's Mrs. Dolores! Did you hear that noise? No? Good.", "¡Soy doña Dolores! ¿Oíste ese ruido? ¿No? Qué bueno."),
    ('N_MrsDolores_T', 'Dolores', "Thank you, honey. Stay warm in there.", "Gracias, mi vida. Abrígate allá adentro."),
    ('N_MrsDolores_H', 'Dolores', "Honey, it's Dolores! Do you need new glasses?", "¡Mi vida, soy Dolores! ¿Necesitas lentes nuevos?", 1.15),
]
WAIT = [
    ("Hello? I don't have all night.", "¿Hola? No tengo toda la noche."),
    ("Could you hurry up a little?", "¿Podrías apurarte un poco?"),
    ("It's cold out here...", "Hace frío aquí afuera..."),
    ("Is anyone working tonight?", "¿Alguien trabaja esta noche?"),
    ("Everything okay in there?", "¿Todo bien ahí adentro?"),
    ("I'm turning into an icicle out here.", "Me voy a congelar aquí afuera."),
]
for nid, who in (('MrFrank', 'Frank'), ('NurseKim', 'Kim'), ('Rico', 'Rico'), ('MrsDolores', 'Dolores')):
    for i, (en, es) in enumerate(WAIT): LINES.append(('N_%s_W%d' % (nid, i + 1), who, en, es))
FAVORS = [
    ("Could you open the gate? I only want to warm my hands.", "¿Me abres la reja? Solo quiero calentarme las manos."),
    ("Let me in for a second. I promise to use the door.", "Déjame entrar un segundo. Prometo usar la puerta."),
    ("Could you turn the sign to closed? Closed forever.", "¿Le das vuelta al letrero? Que diga cerrado. Para siempre."),
    ("Turn the lights off, please. They bother me.", "Apaga las luces, por favor. Me molestan."),
    ("Could you tell the clock to stop? It's so loud.", "¿Le dices al reloj que pare? Hace mucho ruido."),
    ("How many fingers do people have? I put on six.", "¿Cuántos dedos lleva la gente? Yo me puse seis."),
    ("Am I smiling right? I've been practicing.", "¿Estoy sonriendo bien? He estado practicando."),
    ("Do you sell names? Mine ran out.", "¿Venden nombres? El mío ya se gastó."),
    ("Could you ring the bell again? I like the bell.", "¿Tocas la campanita otra vez? Me gusta la campanita."),
    ("Say my name three times. It helps me remember it.", "Di mi nombre tres veces. Me ayuda a recordarlo."),
    ("Do the cans still talk at night? They used to.", "¿Las latas todavía hablan de noche? Antes hablaban."),
    ("Can I borrow your face? Your uniform, I mean.", "¿Me prestas tu cara? Digo, tu uniforme."),
]
STARE = [
    ("I can wait. I can wait a long time.", "Puedo esperar. Puedo esperar mucho tiempo."),
    ("Open up. Open up. Open up.", "Abre. Abre. Abre."),
    ("Why are you looking at me like that?", "¿Por qué me miras así?"),
    ("Aren't you going to open?", "¿No vas a abrir?"),
    ("Look at me. Look at me.", "Mírame. Mírame."),
]
for sx, who in (('M', 'CopyM'), ('F', 'CopyF')):
    for i, (en, es) in enumerate(FAVORS): LINES.append(('C_%s_F%d' % (sx, i + 1), who, en, es))
    for i, (en, es) in enumerate(STARE): LINES.append(('C_%s_W%d' % (sx, i + 1), who, en, es))
if __name__ == '__main__': print(len(LINES), 'lineas')
