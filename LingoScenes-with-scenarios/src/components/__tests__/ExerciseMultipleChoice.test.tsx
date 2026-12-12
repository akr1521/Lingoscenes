import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react-native';
import { ExerciseMultipleChoice } from '@/components/ExerciseMultipleChoice';
import type { Exercise } from '@/types/database';

jest.mock('react-native-reanimated', () => require('react-native-reanimated/mock'));

const baseExercise: Exercise = {
  id: 'ex-mc-1',
  story_id: 'story-1',
  scene_id: null,
  type: 'multiple_choice',
  question: 'What is the capital of France?',
  answer: 'Paris',
  options: ['Berlin', 'Paris', 'Madrid'],
  explanation: null,
  order_index: 0,
  audio_url: null,
};

function renderExercise(overrides: Partial<Exercise> = {}) {
  const onAnswered = jest.fn();
  const exercise = { ...baseExercise, ...overrides };
  render(<ExerciseMultipleChoice exercise={exercise} onAnswered={onAnswered} />);
  return { onAnswered };
}

describe('ExerciseMultipleChoice', () => {
  beforeEach(() => {
    jest.clearAllMocks();
  });

  it('renders the question and one button per option', () => {
    renderExercise();

    expect(screen.getByText('What is the capital of France?')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Berlin' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Paris' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Madrid' })).toBeTruthy();
  });

  it('renders no option buttons when options are null', () => {
    renderExercise({ options: null });

    expect(screen.getByText('What is the capital of France?')).toBeTruthy();
    expect(screen.queryByRole('button')).toBeNull();
  });

  it('reports the correct choice as correct and marks it with a check', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByRole('button', { name: 'Paris' }));

    expect(onAnswered).toHaveBeenCalledWith('Paris', true);
    expect(screen.getByText('✓')).toBeTruthy();
    expect(screen.queryByText('✕')).toBeNull();
  });

  it('reports a wrong choice as incorrect and marks both the wrong pick and the right answer', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByRole('button', { name: 'Berlin' }));

    expect(onAnswered).toHaveBeenCalledWith('Berlin', false);
    expect(screen.getByText('✕')).toBeTruthy();
    expect(screen.getByText('✓')).toBeTruthy();
  });

  it('grades case- and whitespace-insensitively', () => {
    const { onAnswered } = renderExercise({
      answer: '  paris ',
      options: ['Berlin', 'PARIS', 'Madrid'],
    });

    fireEvent.press(screen.getByRole('button', { name: 'PARIS' }));

    expect(onAnswered).toHaveBeenCalledWith('PARIS', true);
  });

  it('accepts only one answer: later presses after reveal are ignored', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByRole('button', { name: 'Berlin' }));
    fireEvent.press(screen.getByRole('button', { name: 'Paris' }));

    expect(onAnswered).toHaveBeenCalledTimes(1);
    expect(onAnswered).toHaveBeenCalledWith('Berlin', false);
  });

  it('disables option buttons after an answer is revealed', () => {
    renderExercise();

    fireEvent.press(screen.getByRole('button', { name: 'Berlin' }));

    expect(screen.getByRole('button', { name: 'Madrid' }).props.accessibilityState?.disabled).toBeTruthy();
  });
});
