import 'package:flutter/material.dart';
import 'package:mix/mix.dart';
import 'package:signals/signals_flutter.dart';

final counter = signal(0);

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.deepPurple)),
      home: const HomePage(),
    );
  }
}

class HomePage extends SignalWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text("Clicker Test"),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: .center,
          children: [
            PressableBox(
              onPress: () => counter.value++,
              child: RowBox(
                style: FlexBoxStyler()
                    .mainAxisSize(.min)
                    .spacing(4)
                    .padding(.symmetric(horizontal: 24, vertical: 12))
                    .color(Colors.indigo)
                    .borderRadius(.circular(12)),
                children: [
                  StyledText(
                    "Count: ${counter.value}",
                    style: TextStyler().color(Colors.white).fontSize(18),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
