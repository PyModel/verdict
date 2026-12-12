import { decide } from "./verdict.ts"

const request = {
  state: "A green apple",
  questions: {
    fruit: { type: "noul", instructions: "Is there fruit?" },
    color: {
      type: "choice",
      instructions: "Which color?",
      criteria: { green: "Green", red: "Red" },
    },
  },
}

try {
  const { answers } = await decide(request, {
    endpoint: process.env.VERDICT_ENDPOINT,
    token: process.env.VERDICT_TOKEN,
  })
  console.log("Fruit probability", answers.fruit.noul)
  console.log("Color", answers.color.choice)
} catch (error) {
  console.error(error.message)
  process.exitCode = 1
}
